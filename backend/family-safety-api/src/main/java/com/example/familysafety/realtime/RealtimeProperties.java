package com.example.familysafety.realtime;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * @param channel          Redis pub/sub channel that fans events out to every API instance
 * @param authTimeout      a socket must authenticate within this time or it is closed
 * @param maxSubscriptions families one socket may follow
 */
@ConfigurationProperties(prefix = "familysafety.realtime")
public record RealtimeProperties(String channel, Duration authTimeout, int maxSubscriptions) {
}
