package com.example.familysafety.family;

import com.example.familysafety.common.error.ApiException;
import java.util.UUID;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Resource-based authorization for family-scoped data. Non-members get 404 (not 403) so that the
 * existence of another family's resources is never revealed.
 */
@Component
public class FamilyAccess {

    private final FamilyMemberRepository members;

    public FamilyAccess(FamilyMemberRepository members) {
        this.members = members;
    }

    @Transactional(readOnly = true)
    public FamilyMember requireGuardian(UUID familyId, UUID userId) {
        return members.findByFamilyIdAndUserId(familyId, userId)
                .filter(FamilyMember::isActive)
                .filter(m -> m.getRole().isGuardian())
                .orElseThrow(() -> ApiException.notFound("Family"));
    }

    @Transactional(readOnly = true)
    public FamilyMember requireChildProfile(UUID familyId, UUID childProfileId) {
        return members.findById(childProfileId)
                .filter(m -> m.getFamilyId().equals(familyId))
                .filter(FamilyMember::isActive)
                .filter(m -> m.getRole() == FamilyMember.Role.CHILD_PROFILE)
                .orElseThrow(() -> ApiException.notFound("Child profile"));
    }
}
