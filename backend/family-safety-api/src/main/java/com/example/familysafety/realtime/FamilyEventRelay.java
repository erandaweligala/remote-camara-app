package com.example.familysafety.realtime;

import com.fasterxml.jackson.databind.ObjectMapper;
import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.redis.connection.RedisConnectionFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.listener.ChannelTopic;
import org.springframework.data.redis.listener.RedisMessageListenerContainer;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

/**
 * After commit, publishes each event on Redis so every API instance delivers it to its own sockets. If Redis is
 * unavailable the event is delivered to this instance's sockets only; clients also re-read state on reconnect,
 * so a lost event costs freshness, not correctness.
 */
@Configuration
public class FamilyEventRelay {

    private static final Logger log = LoggerFactory.getLogger(FamilyEventRelay.class);

    private final StringRedisTemplate redis;
    private final ObjectMapper json;
    private final LiveSessions sessions;
    private final RealtimeProperties props;
    private final MeterRegistry meters;

    public FamilyEventRelay(StringRedisTemplate redis, ObjectMapper json, LiveSessions sessions,
                            RealtimeProperties props, MeterRegistry meters) {
        this.redis = redis;
        this.json = json;
        this.sessions = sessions;
        this.props = props;
        this.meters = meters;
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT, fallbackExecution = true)
    public void relay(FamilyEvent event) {
        try {
            redis.convertAndSend(props.channel(), json.writeValueAsString(event));
        } catch (Exception e) {
            meters.counter("familysafety.realtime.relay.failed").increment();
            log.warn("Event relay unavailable; delivering {} locally only", event.type());
            sessions.deliver(event);
        }
    }

    @Bean
    RedisMessageListenerContainer familyEventListener(RedisConnectionFactory connections) {
        RedisMessageListenerContainer container = new RedisMessageListenerContainer();
        container.setConnectionFactory(connections);
        container.addMessageListener((message, pattern) -> {
            try {
                sessions.deliver(json.readValue(message.getBody(), FamilyEvent.class));
            } catch (Exception e) {
                log.warn("Dropping unreadable family event: {}", e.getClass().getSimpleName());
            }
        }, new ChannelTopic(props.channel()));
        return container;
    }
}
