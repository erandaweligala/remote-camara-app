package com.example.familysafety.common.mail;

/** Outbound transactional email. Message bodies may contain one-time codes: never log them. */
public interface EmailSender {

    void send(String to, String subject, String body);
}
