# Performance alerting

Issue: #20
Status: planned

## Why

Prometheus already collects node, pod and Traefik metrics, but nothing
watches them: `alertmanager.enabled: false` in
`03-argocd-kubernetes/apps/kube-prometheus-stack/values.yaml`. A
saturated node, a throttled pod or a filling disk only shows up when
someone opens Grafana. Alerts are also the first step into performance
work: they force you to decide what "slow" means and to learn which
metrics show it. The certificate expiry alert on the roadmap needs
Alertmanager too.

## Options

### Where notifications go

| Receiver | How | Trade-offs |
|----------|-----|------------|
| **Discord webhook** (preferred) | Alertmanager's built-in `discord_configs` | Free, push to the phone, one secret (the webhook URL). Alert text goes to a third party |
| Telegram bot | Built-in `telegram_configs` | Same as Discord. Needs a bot token and a chat ID |
| Email | Built-in `email_configs` over SMTP | Needs an SMTP account and an app password. Easy to ignore |
| ntfy | `webhook_configs`, either to ntfy.sh or self-hosted | Self-hosted keeps alert text in the homelab, but it's one more service to run. On ntfy.sh the topic name is the only lock |

Keep the receiver's secret out of Git: store it in Bitwarden, sync it with
an ExternalSecret, mount it with `alertmanager.alertmanagerSpec.secrets`,
and reference it with the receiver's `*_file` field (for example
`webhook_url_file`). Check that the Alertmanager version in chart 92.10.1
supports the field.

### Which alerts

1. **Start with the chart's default rules.** They're already loaded.
   Useful ones include `CPUThrottlingHigh`, `KubePodCrashLooping`,
   `KubeMemoryOvercommit`, `NodeFilesystemSpaceFillingUp` and
   `NodeMemoryHighUtilization`. Route `Watchdog` (always firing, by
   design) to a `null` receiver, or later to a dead-man's switch.
2. **Add a `PrometheusRule` with a few performance alerts** in
   `apps/kube-prometheus-stack/`:
   - CPU pressure: `rate(node_pressure_cpu_waiting_seconds_total[5m])`
   - Steal time (the VMs fighting over the Proxmox host):
     `rate(node_cpu_seconds_total{mode="steal"}[5m])`
   - Disk latency: `rate(node_disk_io_time_weighted_seconds_total[5m])`
     or I/O PSI
   - Traefik p99 latency from
     `traefik_service_request_duration_seconds_bucket`
3. **Tune before trusting them.** Watch the queries in Grafana for a week
   to learn what normal looks like on this hardware, then set thresholds
   and `for:` durations. Group alerts and set a long `repeat_interval` so
   a slow night doesn't send 50 messages.

## Security

- **Alert text leaves the homelab** when the receiver is Discord,
  Telegram or ntfy.sh: namespaces, pod and node names, internal IPs. That's
  low risk, but it maps the cluster for whoever reads the channel.
- **The webhook URL or bot token is a credential.** Anyone who has it can
  post to the channel, including fake alerts. Keep it in Bitwarden and the
  ExternalSecret, never in `values.yaml`.
- **The Alertmanager UI can silence alerts.** It has no HTTPRoute today.
  If one is added, put it behind oauth2-proxy like Grafana. That protects
  only the ingress: anything that can reach the Service directly still
  gets in without a login.
- **New egress**: Alertmanager calls the receiver's API from the cluster.

## Open questions

- Which receiver? Discord is the preferred default.
- Quiet hours, or only `severity="critical"` at night?
- Add a dead-man's switch (for example healthchecks.io on `Watchdog`) so
  you learn when monitoring itself is down?
