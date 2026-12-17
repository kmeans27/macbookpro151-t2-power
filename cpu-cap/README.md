# CPU cap in power-saver

`t2-cpu-cap.service` follows power-profiles-daemon and caps all CPU policies
to `/etc/t2-cpu-cap.conf` `MAX_KHZ` only while the active profile is
`power-saver`; `balanced`/`performance` restore the hardware maximum (4.1 GHz
on the i7-8750H).

Benchmark on this i7-8750H (AC, `openssl speed -multi 12 -seconds 4 -evp sha256`):

| Cap | Throughput | Speed | Core J/GB | Package J/GB |
|---|---|---|---|---|
| 1.8 GHz | 1.502 GB/s | 1.00× | 11.21 | 12.08 |
| **1.6 GHz** | 1.334 GB/s | 0.888× | **10.65** | **11.66** |
| 1.5 GHz | 1.252 GB/s | 0.834× | 10.31 | 11.35 |

1.6 GHz saves ~5 % core energy/task at ~11 % lower all-core throughput; 1.5 GHz
is slower with little extra gain. Light interactive load stays below the cap
(typically 0.8–1.4 GHz); only bursts are affected.

```bash
sudo ./install.sh          # installs service + /usr/local/bin + conf (keeps existing conf)
sudo ./set-cap.sh 1600000  # change cap (default 1600000)
sudo ./revert.sh           # remove
```

Service must stay `WantedBy=graphical.target`: power-profiles-daemon starts
after `multi-user.target`, so `WantedBy=multi-user.target` creates an ordering
cycle and systemd drops the job at boot.
