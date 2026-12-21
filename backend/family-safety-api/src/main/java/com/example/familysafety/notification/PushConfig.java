package com.example.familysafety.notification;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

@Configuration
public class PushConfig {

    private static final Logger log = LoggerFactory.getLogger(PushConfig.class);

    @Bean
    PushSender pushSender(PushProperties props, ObjectMapper json) throws IOException {
        if (!props.configured()) {
            log.info("Push notifications are not configured (FCM_PROJECT_ID / FCM_CREDENTIALS_FILE unset)");
            return new DisabledPushSender();
        }
        try (InputStream in = Files.newInputStream(Path.of(props.fcmCredentialsFile()))) {
            return new FcmPushSender(GoogleCredentials.fromStream(in), props.fcmEndpoint(), props.fcmProjectId(),
                    json);
        }
    }

    /** Sends happen off the request thread; a small queue, and extra notifications are dropped, not queued. */
    @Bean
    ThreadPoolTaskExecutor pushExecutor() {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        executor.setThreadNamePrefix("push-");
        executor.setCorePoolSize(2);
        executor.setMaxPoolSize(4);
        executor.setQueueCapacity(500);
        executor.setRejectedExecutionHandler((r, e) -> log.warn("Push queue full; dropping a notification"));
        executor.initialize();
        return executor;
    }
}
