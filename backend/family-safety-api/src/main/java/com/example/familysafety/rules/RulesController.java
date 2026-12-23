package com.example.familysafety.rules;

import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.rules.RulesDtos.DowntimeRequest;
import com.example.familysafety.rules.RulesDtos.RulesResponse;
import com.example.familysafety.rules.RulesDtos.ScreenTimeRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Rules")
@RestController
@RequestMapping("/api/v1/devices/{deviceId}/rules")
public class RulesController {

    private final RulesService rules;

    public RulesController(RulesService rules) {
        this.rules = rules;
    }

    @Operation(summary = "Daily limit and downtime for the device (read by the parent and by the phone)")
    @SecurityRequirement(name = "parentJwt")
    @SecurityRequirement(name = "deviceCredential")
    @GetMapping
    public RulesResponse get(@PathVariable UUID deviceId) {
        return rules.get(CurrentActor.get(), deviceId);
    }

    @Operation(summary = "Set the daily screen-time limit (a reminder on the phone; not enforced)")
    @SecurityRequirement(name = "parentJwt")
    @PutMapping("/screen-time")
    public RulesResponse screenTime(@PathVariable UUID deviceId, @Valid @RequestBody ScreenTimeRequest req) {
        return rules.setScreenTime(CurrentActor.parentUserId(), deviceId, req);
    }

    @Operation(summary = "Replace the downtime schedule (times local to the phone)")
    @SecurityRequirement(name = "parentJwt")
    @PutMapping("/downtime")
    public RulesResponse downtime(@PathVariable UUID deviceId, @Valid @RequestBody DowntimeRequest req) {
        return rules.setDowntime(CurrentActor.parentUserId(), deviceId, req);
    }
}
