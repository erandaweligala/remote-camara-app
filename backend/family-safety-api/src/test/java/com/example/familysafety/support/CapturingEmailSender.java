package com.example.familysafety.support;

import com.example.familysafety.common.mail.EmailSender;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Test outbox replacing SMTP. */
public class CapturingEmailSender implements EmailSender {

    public record Sent(String to, String subject, String body) { }

    private static final Pattern CODE = Pattern.compile("\\b(\\d{6})\\b");

    public final List<Sent> outbox = new CopyOnWriteArrayList<>();

    @Override
    public void send(String to, String subject, String body) {
        outbox.add(new Sent(to, subject, body));
    }

    public List<Sent> to(String email) {
        return outbox.stream().filter(m -> m.to().equalsIgnoreCase(email)).toList();
    }

    public String latestCodeFor(String email) {
        List<Sent> mails = to(email);
        if (mails.isEmpty()) {
            throw new AssertionError("No email sent to " + email);
        }
        Matcher m = CODE.matcher(mails.getLast().body());
        if (!m.find()) {
            throw new AssertionError("No code in email");
        }
        return m.group(1);
    }
}
