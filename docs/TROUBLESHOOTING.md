# Troubleshooting record (14 Dec 2026)

## 1. Worker outage (deliberate)

| Step | Observation |
|---|---|
| Action | `worker-service` scaled to 0 and 60 tasks sent (`scripts/10-demo-troubleshooting.sh`) |
| Metrics | Queue depth rose to 60; tasks were created but none processed |
| Alerts | `ServiceUnavailable` and `TaskQueueBacklog` fired |
| Recovery | Worker scaled back to 1; queued tasks processed and queue depth returned to 0 |

Evidence: `screenshots/06-grafana-app.png`, `09-alerts.png`.

## 2. `AlertmanagerClusterCrashlooping` false positive

| Step | Observation |
|---|---|
| Symptom | Built-in alert reported Alertmanager crash looping |
| Pod check | 0 restarts, no previous container, no back-off events |
| Query | `changes(process_start_time_seconds[10m]) > 0` returned 15 unrelated processes, each with 20 or 21 changes |
| Conclusion | The reported start times move without any restart. The likely cause is clock adjustment in the WSL2 virtual machine, from which start times are derived |
| Action | None in the platform. On servers with a stable, NTP-synchronised clock this should not occur |
