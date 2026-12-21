package com.example.familysafety.audit;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

@Entity
@Table(name = "audit_events")
public class AuditEvent {

    public enum ActorType { USER, DEVICE, SYSTEM }

    @Id
    private UUID id;

    @Enumerated(EnumType.STRING)
    @Column(name = "actor_type", nullable = false)
    private ActorType actorType;

    @Column(name = "actor_id")
    private UUID actorId;

    @Column(name = "family_id")
    private UUID familyId;

    @Column(name = "device_id")
    private UUID deviceId;

    @Column(name = "event_type", nullable = false)
    private String eventType;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "metadata", nullable = false, columnDefinition = "jsonb")
    private Map<String, Object> metadata;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected AuditEvent() {
    }

    public AuditEvent(ActorType actorType, UUID actorId, UUID familyId, UUID deviceId, String eventType,
                      Map<String, Object> metadata, Instant createdAt) {
        this.id = UUID.randomUUID();
        this.actorType = actorType;
        this.actorId = actorId;
        this.familyId = familyId;
        this.deviceId = deviceId;
        this.eventType = eventType;
        this.metadata = metadata;
        this.createdAt = createdAt;
    }

    public UUID getId() { return id; }
    public ActorType getActorType() { return actorType; }
    public UUID getActorId() { return actorId; }
    public UUID getFamilyId() { return familyId; }
    public UUID getDeviceId() { return deviceId; }
    public String getEventType() { return eventType; }
    public Map<String, Object> getMetadata() { return metadata; }
    public Instant getCreatedAt() { return createdAt; }
}
