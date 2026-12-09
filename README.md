# Inception-of-Things (IoT)

42 project: a minimal introduction to Kubernetes with K3s, Vagrant, K3d and Argo CD.
Login: **cfrancie**. VMs are Debian 13 "trixie", the current stable release (`bento/debian-13`), on VirtualBox.

```
p1/  K3s and Vagrant: cfrancieS (server) + cfrancieSW (agent)
p2/  K3s and three apps behind an Ingress (Host-based routing)
p3/  K3d and Argo CD: GitOps from a public GitHub repository
```

Every script lives in `scripts/` and every configuration file in `confs/`.

---

## Part 1: K3s and Vagrant

| Machine      | Role                | IP               |
|--------------|---------------------|------------------|
| `cfrancieS`  | K3s server          | 192.168.56.110   |
| `cfrancieSW` | K3s agent (worker)  | 192.168.56.111   |

Each VM gets 1 CPU and 1024 MB of RAM. The server writes its join token to `p1/confs/node-token`
(shared through `/vagrant`, gitignored), and the worker reads it to join the cluster.

```sh
cd p1
vagrant up
vagrant ssh cfrancieS -c "kubectl get nodes -o wide"   # 2 nodes, both Ready
vagrant ssh cfrancieSW -c "kubectl get nodes -o wide"  # kubectl works on the worker too
vagrant ssh cfrancieS -c "ip a show eth1"              # 192.168.56.110 (the name may be enp0s8: check with `ip a`)
vagrant destroy -f
```

The machines are reached over SSH with no password, using the key that Vagrant generates for each VM
(`vagrant ssh-config` shows it).

## Part 2: K3s and three simple applications

One VM, `cfrancieS` (192.168.56.110), runs K3s in server mode. Traefik, the K3s default ingress
controller, routes requests by their `Host` header:

| Host       | App    | Replicas |
|------------|--------|----------|
| `app1.com` | app1   | 1        |
| `app2.com` | app2   | 3        |
| other      | app3   | 1        |

```sh
cd p2
vagrant up
curl -H "Host: app1.com" http://192.168.56.110     # Hello from app1.
curl -H "Host: app2.com" http://192.168.56.110     # Hello from app2. (pod name changes between calls)
curl http://192.168.56.110                         # Hello from app3.
vagrant ssh cfrancieS -c "kubectl get all,ingress"
vagrant ssh cfrancieS -c "kubectl describe ingress apps-ingress"
```

To test in a browser, add `192.168.56.110 app1.com app2.com` to your hosts file
(`C:\Windows\System32\drivers\etc\hosts` on Windows, `/etc/hosts` on Linux and macOS).

## Part 3: K3d and Argo CD

These scripts run directly on your Linux VM, without Vagrant.

### 1. GitHub repository (one-time setup)

Create a **public** repository whose name contains the login, for example `cfrancie-iot`, and push the
`dev/` folder to it:

```sh
mkdir cfrancie-iot && cd cfrancie-iot
cp -r <this-repo>/p3/confs/dev .
git init -b main && git add dev && git commit -m "v1"
git remote add origin https://github.com/0x36D76289/cfrancie-iot.git
git push -u origin main
```

### 2. Install the tools and create the cluster

```sh
cd p3
sudo ./scripts/install.sh       # Docker, kubectl, k3d, argocd CLI
newgrp docker                   # or log out and back in
./scripts/setup.sh              # REPO_URL defaults to https://github.com/0x36D76289/cfrancie-iot.git
```

`setup.sh` creates the `cfrancie-iot` K3d cluster and the `argocd` and `dev` namespaces, installs
Argo CD and registers the `wil-playground` Application, which has automated sync with prune and
self-heal enabled. At the end it prints the Argo CD admin password.

### 3. Defense checklist

```sh
kubectl get ns                       # argocd, dev
kubectl get pods -n dev              # wil-playground-xxxx Running
curl http://localhost:8888/          # {"status":"ok", "message": "v1"}
kubectl port-forward svc/argocd-server -n argocd 8080:443   # UI on https://localhost:8080 (admin / printed password)
```

To switch versions, run these in the GitHub repository clone:

```sh
sed -i 's/wil42\/playground:v1/wil42\/playground:v2/g' dev/deployment.yaml
git commit -am "v2" && git push
```

Argo CD polls the repository about every 3 minutes. To sync right away, click "Refresh" in the UI or run
`kubectl -n argocd annotate application wil-playground argocd.argoproj.io/refresh=normal --overwrite`.
Then:

```sh
kubectl get pods -n dev              # new pod
curl http://localhost:8888/          # {"status":"ok", "message": "v2"}
```

`./scripts/teardown.sh` deletes the cluster.

### K3s vs K3d

- **K3s** is a lightweight Kubernetes distribution: a single binary that runs as a system service directly
  on a machine (VM or bare metal).
- **K3d** is a wrapper that runs K3s *inside Docker containers*. Each node is a container, so clusters
  can be created and destroyed in seconds on one machine, with no VMs needed.
