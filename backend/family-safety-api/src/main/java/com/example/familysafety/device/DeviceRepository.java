package com.example.familysafety.device;

import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface DeviceRepository extends JpaRepository<Device, UUID> {

    List<Device> findByFamilyIdAndStatusNotOrderByCreatedAt(UUID familyId, Device.Status excluded);
}
