package com.example.familysafety.audit;

import com.example.familysafety.audit.AuditEvent.ActorType;
import java.time.Clock;
import java.util.Map;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Append-only audit trail. Callers must pass only non-sensitive metadata: never passwords, tokens,
 * pairing codes, device credentials, precise location or media.
 */
@Service
public class AuditService {

    private final AuditEventRepository repository;
    private final Clock clock;

    public AuditService(AuditEventRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }

    /** Joins the caller's transaction so the audit row commits or rolls back with the action itself. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(ActorType actorType, UUID actorId, UUID familyId, UUID deviceId, String eventType,
                       Map<String, Object> metadata) {
        repository.save(new AuditEvent(actorType, actorId, familyId, deviceId, eventType,
                metadata == null ? Map.of() : metadata, clock.instant()));
    }

    @Transactional(readOnly = true)
    public Page<AuditEvent> forFamily(UUID familyId, Pageable pageable) {
        return repository.findByFamilyIdOrderByCreatedAtDesc(familyId, pageable);
    }
}
