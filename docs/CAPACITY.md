# 📊 Capacity

Can the nodes take another service? Grafana answers it: how much CPU, memory and disk a node uses, and which pods use
them. The dashboards come with kube-prometheus-stack, so there's nothing to install.

**Quick links:** [✅ Quick check](#-quick-check) · [🚦 Reading the numbers](#-reading-the-numbers) ·
[📍 Which node](#-which-node) · [📈 Dashboards](#-dashboards) · [📏 Sizing a service](#-sizing-a-service) ·
[🧯 If it doesn't fit](#-if-it-doesnt-fit)

---

## ✅ Quick check

Open `https://grafana.home.green-tech-hub.com` → **Dashboards**, and set the time range to **Last 7 days** (all that
Prometheus keeps).

1. **Node Exporter / Nodes**, with **Instance** set to the node the service would run on, usually rpi-03
   ([Which node](#-which-node)). Note:
   - **CPU Usage:** the usual level, and how long the peaks last
   - **Memory Usage:** the highest point, not the average
   - **Disk Space Usage:** the rows for `/` and `/mnt/nvme`
2. **Kubernetes / Compute Resources / Node (Pods)**, same node: which pods account for it.
3. Add the new service's memory **limit** to the memory peak. On an 8 GB node, 256Mi is about 3 %, and 1Gi about 13 %.
4. Compare with the table below.

> [!NOTE]
> **Instance** lists addresses (`<node IP>:9100`), not names. `kubectl get nodes -o wide` shows which is which.

---

## 🚦 Reading the numbers

| On the target node | 🟢 Room for more | 🟡 Look closer | 🔴 Don't add |
|---|---|---|---|
| **Memory:** 7-day peak plus the new limit | under 70 % | 70–80 % | over 80 % |
| **CPU:** sustained use | under 50 % | 50–70 % | over 70 % |
| **Disk:** `/` and `/mnt/nvme` | under 70 % | 70–80 % | over 80 % |
| **Requests:** CPU and memory, with the new service | under 70 % | 70–80 % | over 80 % |

These are starting points, not measured limits. The worst row decides.

- **Memory matters most.** A node short of CPU gets slow. A node short of memory kills pods, and pods can't swap here.
- **Short CPU peaks are fine**, such as the nightly dump or a deploy.
- **Usage and requests are different checks.** Usage says whether the service will run well. Requests are what pods
  reserve, and decide whether it can be scheduled at all, even on an idle node.

The dashboards list requests per pod. For a node's total, read **Allocated resources** at the end of:

```bash
kubectl describe node rpi-03
```

---

## 📍 Which node

Check the node the service will land on. Free memory on another node doesn't help if it can't run there.

| Node | Takes |
|---|---|
| `rpi-03` (Pi 5, 8 GB) | Anything behind the Gateway, and anything storing data on `local-nvme`. **Usually the one to check** |
| `rpi-02` (Pi 4, 8 GB) | Background work: no Gateway route and no NVMe data |
| `rpi-01` (Pi 4, 2 GB) | Nothing new |
| `laptop-01` | Control plane only (tainted) |

---

## 📈 Dashboards

| Question | Dashboard | Look at |
|---|---|---|
| Is a node short of CPU, memory or disk? | **Node Exporter / Nodes** | CPU Usage, Memory Usage, Disk Space Usage |
| Is work queuing on a node? | **Node Exporter / USE Method / Node** | The *Saturation* panels: CPU, memory, disk IO, network |
| Which pods use a node? | **Kubernetes / Compute Resources / Node (Pods)** | Memory Usage (w/o cache), CPU Quota, Memory Quota |
| How much is reserved across the cluster? | **Kubernetes / Compute Resources / Cluster** | CPU and Memory Requests Commitment |
| How much does one service use? | **Kubernetes / Compute Resources / Namespace (Pods)** | Utilisation from requests and from limits |
| Is one pod too small or throttled? | **Kubernetes / Compute Resources / Pod** | CPU Throttling, Memory Usage (WSS) |
| Is a volume filling up? | **Kubernetes / Persistent Volumes** | Volume Space Usage |

> [!WARNING]
> - **The Cluster dashboard hides a full rpi-03.** It averages in laptop-01 and the Pi 4s, which most services can't use.
> - **`local-nvme` volumes have no size limit of their own.** They share the one NVMe disk, so go by `/mnt/nvme` on
>   the Nodes dashboard.

---

## 📏 Sizing a service

1. Start with a guess, from the app's docs or a similar service here. The playground, a small web app, requests
   `10m` CPU and `96Mi`, with a `256Mi` limit.
2. Run it for a week of normal use.
3. Open **Compute Resources / Pod** and adjust:
   - **requests:** near its typical use
   - **memory limit:** about 1.5–2× its peak

> [!TIP]
> Test the heaviest thing the app does, not just idle. For Jellyfin that's a transcode, which can fill every core.

---

## 🧯 If it doesn't fit

In order of effort:

1. **Lower oversized requests.** Look for pods using far less than they request on **Node (Pods)**.
2. **Move background work to rpi-02**, if it needs neither the Gateway nor NVMe data.
3. **Add a node** that can run Envoy, so it can take services behind the Gateway.
