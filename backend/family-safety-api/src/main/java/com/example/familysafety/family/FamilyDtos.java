package com.example.familysafety.family;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public final class FamilyDtos {

    private FamilyDtos() {
    }

    public record CreateFamilyRequest(@NotBlank @Size(max = 100) String name) { }

    public record CreateChildProfileRequest(@NotBlank @Size(max = 100) String displayName) { }

    public record MemberResponse(UUID id, String displayName, FamilyMember.Role role, Instant createdAt) {
        static MemberResponse of(FamilyMember m) {
            return new MemberResponse(m.getId(), m.getDisplayName(), m.getRole(), m.getCreatedAt());
        }
    }

    public record FamilyResponse(UUID id, String name, Instant createdAt, List<MemberResponse> members) { }

    public record FamilySummary(UUID id, String name, Instant createdAt) { }

    public record AuditEventResponse(UUID id, String eventType, String actorType, UUID actorId, UUID deviceId,
                                     Map<String, Object> metadata, Instant createdAt) { }

    public record PageResponse<T>(List<T> items, int page, int size, long totalItems, int totalPages) { }
}
