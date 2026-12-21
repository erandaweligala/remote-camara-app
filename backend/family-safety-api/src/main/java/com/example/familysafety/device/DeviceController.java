package com.example.familysafety.device;

import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.device.DeviceDtos.DeviceResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Devices")
@RestController
@RequestMapping("/api/v1")
public class DeviceController {

    private final DeviceService deviceService;

    public DeviceController(DeviceService deviceService) {
        this.deviceService = deviceService;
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
