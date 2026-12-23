# VECTOR STRIKE — Dedicated Server Hosting & Cost Options

VECTOR STRIKE uses **Godot ENet over UDP (default port `7777`)**. Standard HTTP-only PaaS free tiers (Vercel, Netlify, Cloudflare Workers, Supabase Edge Functions) **do not support raw UDP game servers**.

| Provider / Tier | UDP Support | Free Tier Availability | Estimated Paid Cost | Notes |
|---|---|---|---|---|
| **Self-Hosted / Local LAN Linux PC** | Full UDP `7777` | Free | \$0 | Ideal for initial 2-Android-device LAN/port-forward testing |
| **Oracle Cloud Infrastructure (Always Free)** | Full UDP `7777` (Security List) | Up to 4 ARM Ampere OCPUs, 24 GB RAM | \$0 (Always Free) | Best free-tier option for persistent public Linux `x86_64`/`arm64` ENet hosting |
| **Hetzner Cloud (`CX22`)** | Full UDP `7777` | None | ~\$4.50–\$5.50 / mo | Low-latency EU/US VPS with predictable bandwidth |
| **DigitalOcean / Vultr / AWS Lightsail** | Full UDP `7777` | Limited trial credits only | ~\$5.00–\$6.00 / mo | Easy Ubuntu LTS setup with `ufw allow 7777/udp` |
| **AWS EC2 / GCP Compute Engine** | Full UDP `7777` | `e2-micro` / `t2.micro` (12 mo / limited) | ~\$7.00–\$15.00 / mo | Higher bandwidth egress cost than Hetzner/OCI |

> **Policy:** No paid VPS or hosting subscription has been purchased. Deploy `build/server/vector_strike_server.x86_64` to a chosen host and open **UDP `7777`** when ready for public WAN testing.
