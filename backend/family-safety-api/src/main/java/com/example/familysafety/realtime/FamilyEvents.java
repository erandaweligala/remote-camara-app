package com.example.familysafety.realtime;

import java.time.Clock;
import java.util.Map;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Component;

/**
 * Domain code calls this inside its transaction. Delivery happens only after commit ({@link FamilyEventRelay}),
 * so parents never see an event for a change that was rolled back.
 */
@Component
public class FamilyEvents {

    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public FamilyEvents(ApplicationEventPublisher publisher, Clock clock) {
        this.publisher = publisher;
        this.clock = clock;
    }

    public void publish(FamilyEvent.Type type, UUID familyId, UUID deviceId, Map<String, Object> payload) {
        publisher.publishEvent(new FamilyEvent(UUID.randomUUID(), type, clock.instant(), familyId, deviceId,
                Map.copyOf(payload)));
    }
}
