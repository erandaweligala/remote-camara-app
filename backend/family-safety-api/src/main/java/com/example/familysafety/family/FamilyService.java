package com.example.familysafety.family;

import com.example.familysafety.audit.AuditEvent;
import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.family.FamilyDtos.AuditEventResponse;
import com.example.familysafety.family.FamilyDtos.FamilyResponse;
import com.example.familysafety.family.FamilyDtos.FamilySummary;
import com.example.familysafety.family.FamilyDtos.MemberResponse;
import com.example.familysafety.family.FamilyDtos.PageResponse;
import com.example.familysafety.identity.User;
import com.example.familysafety.identity.UserRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class FamilyService {

    public static final int MAX_PAGE_SIZE = 100;

    private final FamilyRepository families;
    private final FamilyMemberRepository members;
    private final UserRepository users;
    private final FamilyAccess access;
    private final AuditService audit;
    private final Clock clock;

    public FamilyService(FamilyRepository families, FamilyMemberRepository members, UserRepository users,
                         FamilyAccess access, AuditService audit, Clock clock) {
        this.families = families;
        this.members = members;
        this.users = users;
        this.access = access;
        this.audit = audit;
        this.clock = clock;
    }

    @Transactional
    public FamilyResponse create(UUID userId, String name) {
        User user = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
        Instant now = clock.instant();
        Family family = families.save(new Family(name.trim(), userId, now));
        members.save(FamilyMember.guardian(family.getId(), userId, user.getDisplayName(),
                FamilyMember.Role.PARENT, now));
        audit.record(ActorType.USER, userId, family.getId(), null, AuditEventType.FAMILY_CREATED, Map.of());
        return get(userId, family.getId());
    }

    @Transactional(readOnly = true)
    public List<FamilySummary> listForUser(UUID userId) {
        return families.findAllForGuardian(userId).stream()
                .map(f -> new FamilySummary(f.getId(), f.getName(), f.getCreatedAt()))
                .toList();
    }

    @Transactional(readOnly = true)
    public FamilyResponse get(UUID userId, UUID familyId) {
        access.requireGuardian(familyId, userId);
        Family family = families.findById(familyId).orElseThrow(() -> ApiException.notFound("Family"));
        List<MemberResponse> memberList = members
                .findByFamilyIdAndStatusOrderByCreatedAt(familyId, FamilyMember.Status.ACTIVE)
                .stream().map(MemberResponse::of).toList();
        return new FamilyResponse(family.getId(), family.getName(), family.getCreatedAt(), memberList);
    }

    @Transactional
    public MemberResponse createChildProfile(UUID userId, UUID familyId, String displayName) {
        access.requireGuardian(familyId, userId);
        FamilyMember child = members.save(FamilyMember.childProfile(familyId, displayName.trim(), clock.instant()));
        audit.record(ActorType.USER, userId, familyId, null, AuditEventType.CHILD_PROFILE_CREATED,
                Map.of("childProfileId", child.getId().toString()));
        return MemberResponse.of(child);
    }

    @Transactional(readOnly = true)
    public PageResponse<AuditEventResponse> auditEvents(UUID userId, UUID familyId, int page, int size) {
        access.requireGuardian(familyId, userId);
        int safeSize = Math.clamp(size, 1, MAX_PAGE_SIZE);
        Page<AuditEvent> result = audit.forFamily(familyId, PageRequest.of(Math.max(page, 0), safeSize));
        List<AuditEventResponse> items = result.getContent().stream()
                .map(e -> new AuditEventResponse(e.getId(), e.getEventType(), e.getActorType().name(),
                        e.getActorId(), e.getDeviceId(), e.getMetadata(), e.getCreatedAt()))
                .toList();
        return new PageResponse<>(items, result.getNumber(), result.getSize(), result.getTotalElements(),
                result.getTotalPages());
    }
}
