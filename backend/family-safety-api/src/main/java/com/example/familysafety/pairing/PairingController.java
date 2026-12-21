package com.example.familysafety.pairing;

import com.example.familysafety.common.ratelimit.RateLimitProperties;
import com.example.familysafety.common.ratelimit.RateLimiter;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.common.security.StepUpPolicy;
import com.example.familysafety.common.web.ClientIp;
import com.example.familysafety.pairing.PairingDtos.CreatePairingRequest;
import com.example.familysafety.pairing.PairingDtos.PairingCodeRequest;
import com.example.familysafety.pairing.PairingDtos.PairingPreview;
import com.example.familysafety.pairing.PairingDtos.PairingRedeemed;
import com.example.familysafety.pairing.PairingDtos.PairingRequestCreated;
import com.example.familysafety.pairing.PairingDtos.RedeemPairingRequest;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import java.time.Duration;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Pairing")
@RestController
@RequestMapping("/api/v1")
public class PairingController {

    private final PairingService pairingService;
    private final RateLimiter rateLimiter;
    private final RateLimitProperties limits;
    private final StepUpPolicy stepUp;

    public PairingController(PairingService pairingService, RateLimiter rateLimiter, RateLimitProperties limits,
                             StepUpPolicy stepUp) {
        this.stepUp = stepUp;
        this.pairingService = pairingService;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
    }

    @SecurityRequirement(name = "parentJwt")
    @PostMapping("/families/{familyId}/pairing-requests")
    @ResponseStatus(HttpStatus.CREATED)
    public PairingRequestCreated create(@PathVariable UUID familyId, @Valid @RequestBody CreatePairingRequest req) {
        UUID userId = CurrentActor.parentUserId();
        // Adding a monitored device is sensitive: require a recent sign-in.
        stepUp.requireRecentAuthentication();
        rateLimiter.check("pairing-create", userId.toString(), limits.pairingCreatePerHour(), Duration.ofHours(1));
        return pairingService.create(userId, familyId, req.childProfileId(), req.capabilities());
    }

    @PostMapping("/pairing/preview")
    public PairingPreview preview(@Valid @RequestBody PairingCodeRequest req, HttpServletRequest http) {
        rateLimiter.check("pairing-redeem", ClientIp.of(http), limits.pairingRedeemPerMinute(), Duration.ofMinutes(1));
        return pairingService.preview(req.pairingCode());
    }

    @PostMapping("/devices/pair")
    @ResponseStatus(HttpStatus.CREATED)
    public PairingRedeemed redeem(@Valid @RequestBody RedeemPairingRequest req, HttpServletRequest http) {
        rateLimiter.check("pairing-redeem", ClientIp.of(http), limits.pairingRedeemPerMinute(), Duration.ofMinutes(1));
        return pairingService.redeem(req);
    }
}
