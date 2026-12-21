package com.example.familysafety.common.ratelimit;

import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import io.micrometer.core.instrument.MeterRegistry;
import java.time.Clock;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

/**
 * Fixed-window rate limiter backed by Redis. Redis is not the source of truth: if it is unavailable the
 * limiter fails open (requests proceed) and the failure is logged and counted so it can be alerted on.
 */
@Component
public class RateLimiter {

    private static final Logger log = LoggerFactory.getLogger(RateLimiter.class);

    private final StringRedisTemplate redis;
    private final Clock clock;
    private final MeterRegistry meters;

    public RateLimiter(StringRedisTemplate redis, Clock clock, MeterRegistry meters) {
        this.redis = redis;
        this.clock = clock;
        this.meters = meters;
    }

    /** Throws RATE_LIMITED once {@code subject} exceeds {@code limit} calls to {@code bucket} in the window. */
    public void check(String bucket, String subject, int limit, Duration window) {
        long windowIndex = clock.millis() / window.toMillis();
        // Subject is hashed so raw emails / IPs are never written to Redis keys.
        String key = "rl:" + bucket + ":" + SecureTokens.sha256Hex(subject) + ":" + windowIndex;
        Long count;
        try {
            count = redis.opsForValue().increment(key);
            if (count != null && count == 1L) {
                redis.expire(key, window.plusSeconds(1));
            }
        } catch (RuntimeException e) {
            meters.counter("familysafety.ratelimit.unavailable", "bucket", bucket).increment();
            log.warn("Rate limiter unavailable for bucket {}; failing open", bucket);
            return;
        }
        if (count != null && count > limit) {
            meters.counter("familysafety.ratelimit.rejected", "bucket", bucket).increment();
            throw new ApiException(ErrorCode.RATE_LIMITED, "Too many requests, try again later");
        }
    }
}
