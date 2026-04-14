# docker-firewall

**IP-based access control for Docker container ports on Ubuntu/Debian VPS servers.**

Solves the well-known Docker/UFW iptables bypass problem by working directly with the `DOCKER-USER` iptables chain — the correct, Docker-endorsed location for user-defined firewall rules.

---

## The Problem

On Linux servers running both Docker and UFW, `ufw deny from <ip>` **does not block access to Docker-exposed container ports**. This is because Docker adds DNAT rules to the iptables `PREROUTING` chain that redirect incoming packets to container IPs *before* they ever reach UFW's `INPUT` chain.

```
[Packet] → PREROUTING (DNAT → container IP) → FORWARD → DOCKER-USER → DOCKER → container
                                                            ↑
                                                   UFW never consulted
```

Docker provides the `DOCKER-USER` chain specifically for user-defined rules. It sits at position #1 in the `FORWARD` chain, evaluated before Docker's own `DOCKER` chain.

**Real incident:** A Portainer agent on port 9001 was publicly accessible despite a `ufw deny` rule — because Docker's DNAT bypass meant UFW never evaluated the packet. This package generalizes the confirmed DOCKER-USER fix into a reusable tool.

---

## Installation

```bash
# Install directly
curl -fsSL https://raw.githubusercontent.com/neurodental/docker-firewall/main/install.sh | sudo bash

# Or clone and install locally
git clone https://github.com/neurodental/docker-firewall
cd docker-firewall
sudo bash install.sh
```

The installer:
- Installs `docker-fw` CLI to `/usr/local/bin/`
- Installs `docker-fw-watch` event listener to `/usr/local/bin/`
- Creates `/etc/docker-firewall/rules.conf` (rule state)
- Creates `/etc/docker-firewall/rules.sh` (apply script)
- Installs and enables `docker-firewall.service` (runs on boot, after Docker)
- Installs and enables `docker-firewall-watch.service` (re-applies on container restart)

---

## Usage

```bash
# Block an IP from a specific container port
docker-fw deny 203.0.113.5 portainer 9001

# Allow an IP to a specific container port
docker-fw allow 10.0.0.1 myapp 3000

# Allow only your IP, block everyone else
docker-fw allow 10.0.0.1 myapp 3000
docker-fw deny 0.0.0.0/0 myapp 3000

# Block an IP from ALL Docker containers
docker-fw deny 1.2.3.4 all

# Allow an IP to ALL Docker containers (e.g. internal monitoring)
docker-fw allow 10.0.0.0/8 all

# Remove a rule
docker-fw remove 203.0.113.5 portainer 9001
docker-fw remove 1.2.3.4 all

# List all rules with live status
docker-fw list

# Re-apply all rules (idempotent — safe to run anytime)
docker-fw apply

# Show full status: chain contents + service state
docker-fw status
```

---

## How it works

### Rule ordering in DOCKER-USER

```
1. Global ACCEPT rules     (allow <ip> all)
2. Global DROP rules       (deny <ip> all)
3. Per-port ACCEPT rules   (allow <ip> <container> <port>)
4. Per-port DROP rules     (deny <ip> <container> <port>)
5. RETURN                  (default — Docker handles everything else)
```

### Per-container-port rules

1. Resolves the container's current internal IP via `docker inspect`
2. Inserts into `DOCKER-USER`:
   - `ACCEPT` rule: `-s <ip> -d <container-ip> -p tcp --dport <port> -j ACCEPT`
   - `DROP` rule: `-d <container-ip> -p tcp --dport <port> -j DROP` (blocks all others)
3. Saves rule to `rules.conf` using container **name** (not IP, since IPs change on restart)

### Global rules

- `deny <ip> all` → `-s <ip> -j DROP` at the top of DOCKER-USER
- `allow <ip> all` → `-s <ip> -j ACCEPT` at position 1

### Persistence

- **Boot**: `docker-firewall.service` runs `docker-fw apply` after `docker.service`
- **Container restart**: `docker-firewall-watch.service` listens to `docker events` and re-applies rules when any container starts (re-resolving the new container IP)

---

## Files

| Path | Description |
|------|-------------|
| `/usr/local/bin/docker-fw` | Main CLI |
| `/usr/local/bin/docker-fw-watch` | Docker event listener |
| `/etc/docker-firewall/rules.conf` | Rule definitions (human-readable) |
| `/etc/docker-firewall/rules.sh` | Auto-generated apply script |
| `/etc/systemd/system/docker-firewall.service` | Boot persistence |
| `/etc/systemd/system/docker-firewall-watch.service` | Container restart handler |

### rules.conf format

```
ALLOW 10.0.0.1 myapp 3000
DENY 203.0.113.5 portainer 9001
DENY 1.2.3.4 all
ALLOW 10.0.0.0/8 all
```

---

## Edge cases handled

| Scenario | Behaviour |
|----------|-----------|
| Container not running when rule added | Saved to rules.conf; applied on next `docker-fw apply` or container start |
| Container restarts (IP changes) | `docker-fw-watch` detects the start event and re-applies all rules with new IP |
| Multiple networks per container | Rule applied to all IPs across all container networks |
| IPv6 | `ip6tables` rules applied in parallel when IPv6 is available |
| Duplicate rules | `apply` is idempotent — checks with `iptables -C` before inserting |
| Missing DOCKER-USER chain | Created and wired into FORWARD automatically |

---

## Non-goals

- Does **not** touch UFW rules
- Does **not** modify `/etc/docker/daemon.json`
- Does **not** require `iptables: false` in Docker config
- Does **not** wrap or replace Docker commands

---

## Uninstall

```bash
sudo bash uninstall.sh
```

Flushes DOCKER-USER rules, removes binaries and services, optionally removes `/etc/docker-firewall`.

---

## Requirements

- Ubuntu / Debian (or compatible)
- Docker Engine
- iptables
- systemd
- bash 4+

---

*Built by [NeuroDental](https://neurodental.ma) — generalizing a confirmed production fix for the Docker/UFW iptables bypass.*
# docker-firewall
# docker-firewall
