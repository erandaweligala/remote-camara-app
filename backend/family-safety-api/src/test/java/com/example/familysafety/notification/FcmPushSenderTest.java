package com.example.familysafety.notification;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.KeyPairGenerator;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/**
 * Exercises the real service-account flow against a local stand-in for Google's token endpoint and FCM:
 * signed JWT grant → access token → FCM HTTP v1 request. No network access, no real credentials.
 */
class FcmPushSenderTest {

    private final ObjectMapper json = new ObjectMapper();
    private final List<String> tokenGrants = new CopyOnWriteArrayList<>();
    private final List<String> fcmAuth = new CopyOnWriteArrayList<>();
    private final List<JsonNode> fcmBodies = new CopyOnWriteArrayList<>();
    private final AtomicReference<String> fcmPath = new AtomicReference<>();
    private final AtomicReference<Object[]> nextFcmResponse = new AtomicReference<>(new Object[] {200, "{}"});
    private HttpServer server;
    private String base;

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/token", ex -> {
            tokenGrants.add(new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            reply(ex, 200, "{\"access_token\":\"oauth-access-1\",\"expires_in\":3600,\"token_type\":\"Bearer\"}");
        });
        server.createContext("/v1/", ex -> {
            fcmPath.set(ex.getRequestURI().getPath());
            fcmAuth.add(ex.getRequestHeaders().getFirst("Authorization"));
            fcmBodies.add(json.readTree(ex.getRequestBody()));
            Object[] r = nextFcmResponse.get();
            reply(ex, (Integer) r[0], (String) r[1]);
        });
        server.start();
        base = "http://127.0.0.1:" + server.getAddress().getPort();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    @Test
    void sendsAnFcmV1MessageWithAServiceAccountToken() throws Exception {
        FcmPushSender sender = sender();
        PushSender.Result result = sender.send("device-token-1",
                new PushMessage("Family Safety", "Sam's phone paused sharing its status.",
                        Map.of("type", "DEVICE_STATUS_CHANGED", "deviceId", "d1")));

        assertThat(result).isEqualTo(PushSender.Result.SENT);
        assertThat(tokenGrants).hasSize(1);
        String grant = URLDecoder.decode(tokenGrants.get(0), StandardCharsets.UTF_8);
        assertThat(grant).contains("grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion=");

        assertThat(fcmPath.get()).isEqualTo("/v1/projects/demo-project/messages:send");
        assertThat(fcmAuth).containsExactly("Bearer oauth-access-1");
        JsonNode message = fcmBodies.get(0).get("message");
        assertThat(message.get("token").asText()).isEqualTo("device-token-1");
        assertThat(message.get("notification").get("body").asText()).isEqualTo("Sam's phone paused sharing its status.");
        assertThat(message.get("data").get("deviceId").asText()).isEqualTo("d1");
        assertThat(message.get("android").get("notification").get("channel_id").asText())
                .isEqualTo("family_safety_alerts");

        // The OAuth token is cached until it expires.
        sender.send("device-token-2", new PushMessage("t", "b", Map.of()));
        assertThat(tokenGrants).hasSize(1);
        assertThat(fcmAuth).hasSize(2);
    }

    @Test
    void unregisteredTokensAreReportedAsInvalid() throws Exception {
        nextFcmResponse.set(new Object[] {404, """
                {"error":{"code":404,"status":"NOT_FOUND","details":[
                  {"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"UNREGISTERED"}]}}
                """});
        assertThat(sender().send("gone", new PushMessage("t", "b", Map.of())))
                .isEqualTo(PushSender.Result.TOKEN_INVALID);
    }

    @Test
    void serverErrorsAreFailuresNotInvalidTokens() throws Exception {
        nextFcmResponse.set(new Object[] {503, "{\"error\":{\"code\":503}}"});
        assertThat(sender().send("t", new PushMessage("t", "b", Map.of()))).isEqualTo(PushSender.Result.FAILED);
    }

    private FcmPushSender sender() throws Exception {
        KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
        generator.initialize(2048);
        String pem = "-----BEGIN PRIVATE KEY-----\n"
                + Base64.getMimeEncoder(64, "\n".getBytes(StandardCharsets.US_ASCII))
                        .encodeToString(generator.generateKeyPair().getPrivate().getEncoded())
                + "\n-----END PRIVATE KEY-----\n";
        String serviceAccount = json.writeValueAsString(Map.of(
                "type", "service_account",
                "project_id", "demo-project",
                "private_key_id", "test-key",
                "private_key", pem,
                "client_email", "push@demo-project.iam.gserviceaccount.com",
                "client_id", "1",
                "token_uri", base + "/token"));
        GoogleCredentials credentials = GoogleCredentials.fromStream(
                new ByteArrayInputStream(serviceAccount.getBytes(StandardCharsets.UTF_8)));
        return new FcmPushSender(credentials, base, "demo-project", json);
    }

    private static void reply(HttpExchange ex, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().add("Content-Type", "application/json");
        ex.sendResponseHeaders(status, bytes.length);
        ex.getResponseBody().write(bytes);
        ex.close();
    }
}
