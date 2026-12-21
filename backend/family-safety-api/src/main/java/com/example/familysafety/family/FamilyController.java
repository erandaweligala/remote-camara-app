package com.example.familysafety.family;

import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.family.FamilyDtos.AuditEventResponse;
import com.example.familysafety.family.FamilyDtos.CreateChildProfileRequest;
import com.example.familysafety.family.FamilyDtos.CreateFamilyRequest;
import com.example.familysafety.family.FamilyDtos.FamilyResponse;
import com.example.familysafety.family.FamilyDtos.FamilySummary;
import com.example.familysafety.family.FamilyDtos.MemberResponse;
import com.example.familysafety.family.FamilyDtos.PageResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "Families")
@SecurityRequirement(name = "parentJwt")
@RestController
@RequestMapping("/api/v1/families")
public class FamilyController {

    private final FamilyService familyService;

    public FamilyController(FamilyService familyService) {
        this.familyService = familyService;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public FamilyResponse create(@Valid @RequestBody CreateFamilyRequest req) {
        return familyService.create(CurrentActor.parentUserId(), req.name());
    }

    @GetMapping
    public List<FamilySummary> list() {
        return familyService.listForUser(CurrentActor.parentUserId());
    }

    @GetMapping("/{familyId}")
    public FamilyResponse get(@PathVariable UUID familyId) {
        return familyService.get(CurrentActor.parentUserId(), familyId);
    }

    @PostMapping("/{familyId}/children")
    @ResponseStatus(HttpStatus.CREATED)
    public MemberResponse createChild(@PathVariable UUID familyId, @Valid @RequestBody CreateChildProfileRequest req) {
        return familyService.createChildProfile(CurrentActor.parentUserId(), familyId, req.displayName());
    }

    @GetMapping("/{familyId}/audit-events")
    public PageResponse<AuditEventResponse> auditEvents(@PathVariable UUID familyId,
                                                        @RequestParam(defaultValue = "0") int page,
                                                        @RequestParam(defaultValue = "50") int size) {
        return familyService.auditEvents(CurrentActor.parentUserId(), familyId, page, size);
    }
}
