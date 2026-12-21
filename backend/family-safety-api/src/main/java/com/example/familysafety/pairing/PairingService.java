package com.example.familysafety.pairing;

import com.example.familysafety.device.Capability;
import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.device.DeviceService;
import com.example.familysafety.device.DeviceService.IssuedDevice;
import com.example.familysafety.family.Family;
import com.example.familysafety.family.FamilyAccess;
import com.example.familysafety.family.FamilyMember;
import com.example.familysafety.family.FamilyMemberRepository;
import com.example.familysafety.family.FamilyRepository;
import com.example.familysafety.identity.User;
import com.example.familysafety.identity.UserRepository;
import com.example.familysafety.pairing.PairingDtos.PairingPreview;
import com.example.familysafety.pairing.PairingDtos.PairingRedeemed;
import com.example.familysafety.pairing.PairingDtos.PairingRequestCreated;
import com.example.familysafety.pairing.PairingDtos.RedeemPairingRequest;
import java.time.Clock;
import java.time.Instant;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Secure device pairing: a parent creates a short-lived, single-use code; the child device previews who is
 * asking and for what, then redeems the code; the parent confirms before the device becomes ACTIVE.
 */
@Service
public class PairingService {

    /** 12 Crockford base32 characters = 60 bits of entropy. */
    static final int CODE_LENGTH = 12;
    static final String QR_SCHEME = "familysafety://pair?code=";
    private static final String INVALID = "Pairing code is invalid or has expired";

    private final PairingRequestRepository requests;
    private final FamilyRepository families;
    private final FamilyMemberRepository members;
    private final FamilyAccess access;
    private final DeviceService devices;
    private final AuditService audit;
    private final PairingProperties props;
    private final UserRepository users;
    private final Clock clock;

    public PairingService(PairingRequestRepository requests, FamilyRepository families,
                          FamilyMemberRepository members, FamilyAccess access, DeviceService devices,
                          AuditService audit, PairingProperties props, UserRepository users, Clock clock) {
        this.users = users;
        this.requests = requests;
        this.families = families;
        this.members = members;
        this.access = access;
        this.devices = devices;
        this.audit = audit;
        this.props = props;
        this.clock = clock;
    }

    @Transactional
    public PairingRequestCreated create(UUID userId, UUID familyId, UUID childProfileId,
                                        List<Capability> capabilities) {
        access.requireGuardian(familyId, userId);
        access.requireChildProfile(familyId, childProfileId);
        if (!users.findById(userId).map(User::isEmailVerified).orElse(false)) {
            throw new ApiException(ErrorCode.EMAIL_NOT_VERIFIED, "Verify your email address before pairing a device");
        }
        List<Capability> requested = capabilities == null || capabilities.isEmpty()
                ? List.of(Capability.DEVICE_STATUS)
                : List.copyOf(EnumSet.copyOf(capabilities));
        Instant now = clock.instant();
        String code = SecureTokens.pairingCode(CODE_LENGTH);
        PairingRequest request = requests.save(new PairingRequest(familyId, childProfileId, userId,
                hash(code), requested, now.plus(props.tokenTtl()), now));
        audit.record(ActorType.USER, userId, familyId, null, AuditEventType.PAIRING_REQUEST_CREATED,
                Map.of("pairingRequestId", request.getId().toString(),
                        "childProfileId", childProfileId.toString(),
                        "capabilities", requested.stream().map(Enum::name).toList()));
        return new PairingRequestCreated(request.getId(), code, QR_SCHEME + code, request.getExpiresAt(), requested);
    }

    /** Read-only: lets the child see the family and requested features before agreeing. Does not consume. */
    @Transactional(readOnly = true)
    public PairingPreview preview(String rawCode) {
        PairingRequest request = requests.findByTokenHash(hash(rawCode))
                .filter(r -> r.isRedeemable(clock.instant()))
                .orElseThrow(() -> new ApiException(ErrorCode.PAIRING_TOKEN_INVALID, INVALID));
        Family family = families.findById(request.getFamilyId())
                .orElseThrow(() -> new ApiException(ErrorCode.PAIRING_TOKEN_INVALID, INVALID));
        String childName = members.findById(request.getChildProfileId())
                .map(FamilyMember::getDisplayName).orElse("");
        return new PairingPreview(family.getName(), childName, request.getRequestedCapabilities(),
                request.getExpiresAt());
    }

    @Transactional
    public PairingRedeemed redeem(RedeemPairingRequest req) {
        Instant now = clock.instant();
        String tokenHash = hash(req.pairingCode());
        if (requests.consume(tokenHash, now) != 1) {
            throw new ApiException(ErrorCode.PAIRING_TOKEN_INVALID, INVALID);
        }
        PairingRequest request = requests.findByTokenHash(tokenHash)
                .orElseThrow(() -> new ApiException(ErrorCode.PAIRING_TOKEN_INVALID, INVALID));
        IssuedDevice issued = devices.registerPendingDevice(request.getFamilyId(), request.getChildProfileId(),
                request.getId(), req.platform(), req.deviceName().trim(), req.deviceModel(), req.appVersion(),
                request.getRequestedCapabilities());
        audit.record(ActorType.DEVICE, issued.device().getId(), request.getFamilyId(), issued.device().getId(),
                AuditEventType.DEVICE_PAIRING_REDEEMED,
                Map.of("pairingRequestId", request.getId().toString(), "platform", req.platform().name()));
        return new PairingRedeemed(issued.device().getId(), request.getFamilyId(), issued.device().getStatus(),
                issued.rawCredential(), issued.credentialExpiresAt());
    }

    private static String hash(String rawCode) {
        return SecureTokens.sha256Hex(SecureTokens.normalizePairingCode(rawCode));
    }
}
