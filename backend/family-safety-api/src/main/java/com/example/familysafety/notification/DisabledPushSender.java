package com.example.familysafety.notification;

/** Used when FCM is not configured: sends nothing and says so; never pretends a notification went out. */
public class DisabledPushSender implements PushSender {

    @Override
    public boolean available() {
        return false;
    }

    @Override
    public Result send(String token, PushMessage message) {
        return Result.FAILED;
    }
}
