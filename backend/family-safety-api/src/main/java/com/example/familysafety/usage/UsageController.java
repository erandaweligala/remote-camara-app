package com.example.familysafety.usage;

import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.usage.UsageDtos.UsageAccessRequest;
import com.example.familysafety.usage.UsageDtos.UsageSummaryResponse;
import com.example.familysafety.usage.UsageDtos.UsageUploadRequest;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.time.LocalDate;
import java.util.UUID;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Usage")
@RestController
@RequestMapping("/api/v1/devices/{deviceId}")
public class UsageController {

    private final UsageService usage;

    public UsageController(UsageService usage) {
        this.usage = usage;
    }

    @Operation(summary = "Daily per-app foreground time for whole local days; each day replaces what was stored")
    @SecurityRequirement(name = "deviceCredential")
    @PostMapping("/usage/daily")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void upload(@PathVariable UUID deviceId, @Valid @RequestBody UsageUploadRequest req) {
        usage.upload(CurrentActor.device(), deviceId, req);
    }

    @Operation(summary = "Whether the child has granted Android Usage Access")
    @SecurityRequirement(name = "deviceCredential")
    @PutMapping("/usage-access")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void access(@PathVariable UUID deviceId, @Valid @RequestBody UsageAccessRequest req) {
        usage.reportAccess(CurrentActor.device(), deviceId, req.granted());
    }

    @Operation(summary = "Daily usage summaries; defaults to the last 7 local days of the device")
    @SecurityRequirement(name = "parentJwt")
    @SecurityRequirement(name = "deviceCredential")
    @GetMapping("/usage")
    public UsageSummaryResponse read(
            @PathVariable UUID deviceId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return usage.read(CurrentActor.get(), deviceId, from, to);
    }
}
