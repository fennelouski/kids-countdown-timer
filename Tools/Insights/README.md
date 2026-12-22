# Feedback and timer activity

## Reading feedback

Mail goes to the public support address on the website. Filter subjects beginning with **Kids Countdown ·** into Feedback, Suggestion and Report a problem. The subject also contains the platform and version. The sender chooses the message, screenshot and optional usage summary. Anyone who can see a TV email QR code can decode its draft. Ask for cropped screenshots and delete sensitive material from the inbox. Never copy a family’s message or attachment directly into a public issue.

Open [index.html](index.html) locally in a browser to inspect the counters line from one email. Only paste the line of counts. The dashboard keeps it in the page’s memory until Clear or reload. Local counts are cumulative, so two messages from one family could overlap.

## Understanding the numbers

A timer open counts a new or reopened player. A finish counts playback observed reaching zero. The duration bands cover up to five minutes, over five through twenty minutes, and longer than twenty minutes. Long-running date timers have their own category. App opens count once per process. Background counts group related scenes. Reports do not identify a person, measure unique users, or reconstruct sessions. A family can review its totals and disable counting to clear the device.

## Optional automatic collection

The checked-in apps use local counters with separate consent for attaching them to email. No automatic service is configured. The local server uses Node 24 and built-in SQLite. Run from the repository root.

```sh
node --test Tests/usage.test.mjs
node Tools/Insights/server.mjs
```

The dashboard is at `http://127.0.0.1:8177`. No account system is provided. Keep that port on a trusted private machine. The separate intake port 8176 accepts only POST requests at `/api/usage`. By default the database lives under ignored `.build/insights`. For a service, choose a private persistent directory with `COUNTDOWN_STORE`. Keep the dashboard, database and backups out of public site files.

Before enabling automatic collection, review the [Kids Category rules](https://developer.apple.com/app-store/review/guidelines/#kids-category), parental consent requirements, privacy policy, App Store disclosures, privacy manifest and hosting/log retention with the owner. An adult challenge is not verified parental consent. Provide the applicable consent flow before enabling the endpoint. The Mac sandbox would also need outgoing network access.

For an approved deployment, route only HTTPS POST requests for `https://countdown.nathanfennel.com/api/usage` to the private intake. Do not expose the dashboard. Disable request and IP logs, enforce a small body limit and apply traffic limits at the proxy. The intake accepts untrusted clients and the counts could be inflated. No service credentials belong in the apps. Add the exact URL as the `CountdownUsageEndpoint` Info.plist value only in approved builds. Changing from local-only mode requires a fresh opt-in.

The client batches at least ten counter increments and tries at most once per day when new activity occurs. Each batch has a random retry token independent of the device. The server deduplicates within seven days and retains daily aggregate totals for 90 days. Dates denote server receipt in UTC. An offline retry beyond the deduplication window could repeat a batch. Turning sharing off cancels the local queue. Already aggregated totals have no individual record to retrieve.
