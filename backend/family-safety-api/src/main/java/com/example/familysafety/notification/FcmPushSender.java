package com.example.familysafety.notification;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * FCM HTTP v1 sender authenticated with a service account. Tokens and message bodies are never logged.
 * Messages are "notification + data" with high priority only for the visible part Android shows.
 */
public class FcmPushSender implements PushSender {

    static final String SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
    private static final Logger log = LoggerFactory.getLogger(FcmPushSender.class);

    private final GoogleCredentials credentials;
    private final URI sendUri;
    private final ObjectMapper json;
    private final HttpClient http;

    public FcmPushSender(GoogleCredentials credentials, String endpoint, String projectId, ObjectMapper json) {
        this.credentials = credentials.createScoped(List.of(SCOPE));
        this.sendUri = URI.create(endpoint + "/v1/projects/" + projectId + "/messages:send");
        this.json = json;
        this.http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    }

    @Override
    public boolean available() {
        return true;
    }

    @Override
    public Result send(String token, PushMessage message) {
        try {
            credentials.refreshIfExpired();
            String accessToken = credentials.getAccessToken().getTokenValue();
            Map<String, Object> body = Map.of("message", Map.of(
                    "token", token,
                    "notification", Map.of("title", message.title(), "body", message.body()),
                    "data", message.data(),
                    "android", Map.of("priority", "NORMAL",
                            "notification", Map.of("channel_id", "family_safety_alerts"))));
            HttpRequest request = HttpRequest.newBuilder(sendUri)
                    .timeout(Duration.ofSeconds(10))
                    .header("Authorization", "Bearer " + accessToken)
                    .header("Content-Type", "application/json; UTF-8")
                    .POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body)))
                    .build();
            HttpResponse<String> response = http.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() / 100 == 2) {
                return Result.SENT;
            }
            if (isUnregistered(response)) {
                return Result.TOKEN_INVALID;
            }
            log.warn("FCM send failed with HTTP {}", response.statusCode());
            return Result.FAILED;
        } catch (IOException e) {
            log.warn("FCM send failed: {}", e.getClass().getSimpleName());
            return Result.FAILED;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return Result.FAILED;
        }
    }

    /** FCM answers 404 UNREGISTERED for uninstalled apps and 400 INVALID_ARGUMENT for malformed tokens. */
    private boolean isUnregistered(HttpResponse<String> response) {
        if (response.statusCode() != 404 && response.statusCode() != 400) {
            return false;
        }
        try {
            JsonNode details = json.readTree(response.body()).path("error").path("details");
            for (JsonNode d : details) {
                String code = d.path("errorCode").asText("");
                if (code.equals("UNREGISTERED") || code.equals("INVALID_ARGUMENT")) {
                    return true;
                }
            }
        } catch (IOException ignored) {
            // fall through
        }
        return response.statusCode() == 404;
    }
}
