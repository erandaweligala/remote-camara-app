package com.example.familysafety.device;

import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.device.DeviceDtos.BackgroundReportingRequest;
import com.example.familysafety.device.DeviceDtos.DeviceResponse;
import com.example.familysafety.device.DeviceDtos.DeviceStatusResponse;
import com.example.familysafety.device.DeviceDtos.HeartbeatRequest;
import com.example.familysafety.device.DeviceDtos.SharingRequest;
import com.example.familysafety.device.DeviceDtos.TelemetryRequest;
import io.swagger.v3.oas.annotations.Operation;
import jakarta.validation.Valid;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Devices")
@RestController
@RequestMapping("/api/v1")
public class DeviceController {

    private final DeviceService deviceService;
    private final DeviceReportingService reporting;

    public DeviceController(DeviceService deviceService, DeviceReportingService reporting) {
        this.deviceService = deviceService;
        this.reporting = reporting;
    }

    @SecurityRequirement(name = "parentJwt")
    @GetMapping("/families/{familyId}/devices")
    public List<DeviceResponse> list(@PathVariable UUID familyId) {
        return deviceService.listForFamily(CurrentActor.parentUserId(), familyId);
    }

    @SecurityRequirement(name = "parentJwt")
    @SecurityRequirement(name = "deviceCredential")
    @GetMapping("/devices/{deviceId}")
    public DeviceResponse get(@PathVariable UUID deviceId) {
        return deviceService.get(CurrentActor.get(), deviceId);
    }

    @SecurityRequirement(name = "parentJwt")
    @SecurityRequirement(name = "deviceCredential")
    @GetMapping("/devices/{deviceId}/status")
    public DeviceStatusResponse status(@PathVariable UUID deviceId) {
        return deviceService.status(CurrentActor.get(), deviceId);
    }

    @Operation(summary = "Device heartbeat while it shares device status")
    @SecurityRequirement(name = "deviceCredential")
    @PostMapping("/devices/{deviceId}/heartbeat")
    public DeviceStatusResponse heartbeat(@PathVariable UUID deviceId,
                                          @Valid @RequestBody(required = false) HeartbeatRequest req) {
        return reporting.heartbeat(CurrentActor.device(), deviceId, req);
    }

    @Operation(summary = "Battery and network reading from the device")
    @SecurityRequirement(name = "deviceCredential")
    @PostMapping("/devices/{deviceId}/telemetry")
    public DeviceStatusResponse telemetry(@PathVariable UUID deviceId, @Valid @RequestBody TelemetryRequest req) {
        return reporting.telemetry(CurrentActor.device(), deviceId, req);
    }

    @Operation(summary = "The child pauses or resumes sharing a capability; parents cannot change this")
    @SecurityRequirement(name = "deviceCredential")
    @PutMapping("/devices/{deviceId}/sharing")
    public DeviceStatusResponse sharing(@PathVariable UUID deviceId, @Valid @RequestBody SharingRequest req) {
        return reporting.setSharing(CurrentActor.device(), deviceId, req);
    }

    @Operation(summary = "The child allows or stops status reporting while the app is closed")
    @SecurityRequirement(name = "deviceCredential")
    @PutMapping("/devices/{deviceId}/background-reporting")
    public DeviceStatusResponse backgroundReporting(@PathVariable UUID deviceId,
                                                    @Valid @RequestBody BackgroundReportingRequest req) {
        return reporting.setBackgroundReporting(CurrentActor.device(), deviceId, req.enabled());
    }

    @SecurityRequirement(name = "parentJwt")
    @PostMapping("/devices/{deviceId}/confirm")
    public DeviceResponse confirm(@PathVariable UUID deviceId) {
        return deviceService.confirm(CurrentActor.parentUserId(), deviceId);
    }

    @SecurityRequirement(name = "parentJwt")
    @SecurityRequirement(name = "deviceCredential")
    @DeleteMapping("/devices/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unlink(@PathVariable UUID deviceId) {
        deviceService.unlink(CurrentActor.get(), deviceId);
    }
}
