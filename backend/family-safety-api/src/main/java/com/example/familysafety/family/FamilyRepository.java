package com.example.familysafety.family;

import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface FamilyRepository extends JpaRepository<Family, UUID> {

    @Query("""
            select f from Family f where f.id in (
              select m.familyId from FamilyMember m
              where m.userId = :userId and m.status = 'ACTIVE' and m.role in ('PARENT', 'CO_PARENT'))
            order by f.createdAt""")
    List<Family> findAllForGuardian(UUID userId);
}
