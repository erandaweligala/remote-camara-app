package com.example.familysafety.security;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.familysafety.IntegrationTest;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** One family's parent or device must never read or change another family's resources. */
class CrossFamilyAuthorizationIT extends IntegrationTest {

    Parent alice;
    Parent mallory;
    UUID aliceFamily;
    UUID aliceChild;
    PairedDevice aliceDevice;
    PairedDevice malloryDevice;

    @BeforeEach
    void setUp() throws Exception {
        alice = registerParent();
        aliceFamily = createFamily(alice);
        aliceChild = createChild(alice, aliceFamily);
        aliceDevice = pairConfirmedDevice(alice, aliceFamily);

        mallory = registerParent();
        malloryDevice = pairConfirmedDevice(mallory, createFamily(mallory));
    }

    @Test
    void otherParentGetsNotFoundForEveryFamilyResource() throws Exception {
        String m = mallory.accessToken();
        call(get("/api/v1/families/" + aliceFamily), m, null, 404);
        call(get("/api/v1/families/" + aliceFamily + "/devices"), m, null, 404);
        call(get("/api/v1/families/" + aliceFamily + "/audit-events"), m, null, 404);
        call(post("/api/v1/families/" + aliceFamily + "/children"), m, Map.of("displayName", "X"), 404);
        call(post("/api/v1/families/" + aliceFamily + "/pairing-requests"), m,
                Map.of("childProfileId", aliceChild.toString()), 404);
        call(get("/api/v1/devices/" + aliceDevice.deviceId()), m, null, 404);
        call(post("/api/v1/devices/" + aliceDevice.deviceId() + "/confirm"), m, null, 404);
        call(del("/api/v1/devices/" + aliceDevice.deviceId()), m, null, 404);
        // Alice's device is untouched.
        call(get("/api/v1/devices/" + aliceDevice.deviceId()), aliceDevice.credential(), null, 200);
    }

    @Test
    void parentCannotPairUsingAnotherFamilysChildProfile() throws Exception {
        UUID malloryFamily = createFamily(mallory);
        call(post("/api/v1/families/" + malloryFamily + "/pairing-requests"), mallory.accessToken(),
                Map.of("childProfileId", aliceChild.toString()), 404);
    }

    @Test
    void deviceCannotReadOrUnlinkAnotherDevice() throws Exception {
        call(get("/api/v1/devices/" + aliceDevice.deviceId()), malloryDevice.credential(), null, 404);
        call(del("/api/v1/devices/" + aliceDevice.deviceId()), malloryDevice.credential(), null, 404);
    }

    @Test
    void deviceCredentialCannotUseParentEndpoints() throws Exception {
        String dev = aliceDevice.credential();
        call(get("/api/v1/me"), dev, null, 403);
        call(get("/api/v1/families/" + aliceFamily), dev, null, 403);
        call(post("/api/v1/devices/" + aliceDevice.deviceId() + "/confirm"), dev, null, 403);
    }

    @Test
    void forgedDeviceCredentialIsRejected() throws Exception {
        call(get("/api/v1/devices/" + aliceDevice.deviceId()), "fsd_forged" + UUID.randomUUID(), null, 401);
    }
}
