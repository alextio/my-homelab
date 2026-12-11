#!/usr/bin/env python3
"""Summarise what a change does to cluster resources and security.

Compares two renders from ci/render.py (ci/diff.sh <base> <keep-dir>
leaves them in <keep-dir>/base and <keep-dir>/head) and prints a Markdown
report:

- resources, per workload: CPU/memory requests and limits times replicas,
  PVC sizes, workloads added or removed, CronJob schedules;
- security: privileged containers, hostPath volumes, hostNetwork/hostPID/
  hostIPC, added capabilities, RBAC objects, NetworkPolicies, LoadBalancer
  Services, and HTTPRoutes/Ingresses (and the other route kinds).

Exits 1 when any of these changed, 0 when none did. CI's `impact` job
posts the report on the PR, and .claude/hooks/merge-gate.sh lets an agent
merge a PR that touches 03-argocd-kubernetes/ only when that job passed.

Usage: ci/impact.py <base-render-dir> <head-render-dir>
"""

import re
import sys
from pathlib import Path

import yaml

MARKER = "<!-- k8s-impact -->"

# Where each workload kind keeps its pod spec.
POD_SPEC = {
    "Deployment": ("spec", "template", "spec"),
    "StatefulSet": ("spec", "template", "spec"),
    "DaemonSet": ("spec", "template", "spec"),
    "ReplicaSet": ("spec", "template", "spec"),
    "Job": ("spec", "template", "spec"),
    "CronJob": ("spec", "jobTemplate", "spec", "template", "spec"),
    "Pod": ("spec",),
}
RBAC = {"Role", "ClusterRole", "RoleBinding", "ClusterRoleBinding"}
ROUTES = {"HTTPRoute", "GRPCRoute", "TLSRoute", "TCPRoute", "UDPRoute", "Ingress", "IngressRoute",
          "IngressRouteTCP", "IngressRouteUDP"}

SUFFIX = {"Ki": 2**10, "Mi": 2**20, "Gi": 2**30, "Ti": 2**40, "Pi": 2**50, "Ei": 2**60,
          "n": 1e-9, "u": 1e-6, "m": 1e-3, "k": 1e3, "M": 1e6, "G": 1e9, "T": 1e12, "P": 1e15, "E": 1e18}


def quantity(q):
    """A Kubernetes quantity ("250m", "1.5", "512Mi", "1e3") as a float."""
    if q is None:
        return None
    m = re.fullmatch(r"([+-]?[0-9.]+(?:[eE][+-]?[0-9]+)?)([A-Za-z]*)", str(q).strip())
    if not m or m.group(2) not in SUFFIX and m.group(2):
        return None
    return float(m.group(1)) * SUFFIX.get(m.group(2), 1)


def fmt_cpu(v):
    if v is None:
        return "none"
    if v == 0:
        return "0"
    return f"{v * 1000:.0f}m" if v < 1 else f"{v:g}"


def fmt_bytes(v):
    if v is None:
        return "none"
    for unit, size in (("Ti", 2**40), ("Gi", 2**30), ("Mi", 2**20), ("Ki", 2**10)):
        if v >= size:
            return f"{v / size:.3g}{unit}"
    return f"{v:g}"


def dig(doc, path):
    for p in path:
        if not isinstance(doc, dict):
            return None
        doc = doc.get(p)
    return doc


def load(render_dir):
    """{key: doc} for every object in a render, key = app/kind/namespace/name."""
    objs = {}
    for f in sorted(Path(render_dir).glob("*.yaml")):
        if f.name == "_applications.yaml":
            continue
        # libyaml when the wheel has it: a render is ~17 MB of mostly CRDs.
        for doc in yaml.load_all(f.read_text(), Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader)):
            if not isinstance(doc, dict) or not doc.get("kind"):
                continue
            md = doc.get("metadata") or {}
            ns = md.get("namespace") or "-"
            objs[f"{f.stem}/{doc['kind']}/{ns}/{md.get('name')}"] = doc
    return objs


def pod_resources(pod):
    """Effective per-pod requests and limits: {"requests.cpu": float|None, ...}.

    Regular containers and sidecars (init containers with restartPolicy
    Always) add up; a plain init container counts when it alone is bigger.
    A missing request defaults to the limit; a missing limit is unbounded.
    """
    regular = list(pod.get("containers") or [])
    inits = []
    for c in pod.get("initContainers") or []:
        (regular if c.get("restartPolicy") == "Always" else inits).append(c)

    def one(c, kind, res):
        r = c.get("resources") or {}
        v = quantity((r.get(kind) or {}).get(res))
        if v is None and kind == "requests":
            v = quantity((r.get("limits") or {}).get(res))
            return v or 0.0
        return v

    out = {}
    for kind in ("requests", "limits"):
        for res in ("cpu", "memory"):
            vals = [one(c, kind, res) for c in regular]
            total = None if None in vals else sum(vals)
            for c in inits:
                v = one(c, kind, res)
                if total is not None and (v is None or v > total):
                    total = v
            out[f"{kind}.{res}"] = total
    return out


def workload(doc):
    kind = doc["kind"]
    spec = doc.get("spec") or {}
    if kind == "Cluster" and doc.get("apiVersion", "").startswith("postgresql.cnpg.io/"):
        replicas = spec.get("instances", 1)
        r = spec.get("resources") or {}
        pod = {"containers": [{"resources": r}]}
        storage = [quantity(dig(spec, ("storage", "size"))), quantity(dig(spec, ("walStorage", "size")))]
        sec = {}
    else:
        pod = dig(doc, POD_SPEC[kind]) or {}
        replicas = {"DaemonSet": "per node", "Pod": 1, "CronJob": 1}.get(kind)
        if replicas is None:
            replicas = spec.get("parallelism" if kind == "Job" else "replicas")
            replicas = 1 if replicas is None else replicas
        storage = [quantity(dig(t, ("spec", "resources", "requests", "storage")))
                   for t in spec.get("volumeClaimTemplates") or []]
        sec = security(pod)
    n = replicas if isinstance(replicas, int) else 1
    per_pod = pod_resources(pod)
    w = {"replicas": replicas}
    for k, v in per_pod.items():
        w[k] = None if v is None else v * n
    w["storage"] = None if not storage else sum(s or 0 for s in storage) * n
    if kind == "CronJob":
        w["schedule"] = spec.get("schedule")
        w["suspend"] = bool(spec.get("suspend"))
    w["security"] = sec
    return w


def security(pod):
    sec = {}
    for flag in ("hostNetwork", "hostPID", "hostIPC"):
        if pod.get(flag):
            sec[flag] = True
    paths = sorted(dig(v, ("hostPath", "path")) for v in pod.get("volumes") or [] if v.get("hostPath"))
    if paths:
        sec["hostPath"] = paths
    priv, caps = [], []
    for c in (pod.get("containers") or []) + (pod.get("initContainers") or []) + (pod.get("ephemeralContainers") or []):
        sc = c.get("securityContext") or {}
        if sc.get("privileged"):
            priv.append(c.get("name"))
        for cap in dig(sc, ("capabilities", "add")) or []:
            caps.append(f"{c.get('name')}: {cap}")
    if priv:
        sec["privileged"] = sorted(priv)
    if caps:
        sec["capabilities"] = sorted(caps)
    return sec


def is_workload(doc):
    return doc["kind"] in POD_SPEC or (
        doc["kind"] == "Cluster" and doc.get("apiVersion", "").startswith("postgresql.cnpg.io/"))


def lb_view(doc):
    spec = doc.get("spec") or {}
    if spec.get("type") != "LoadBalancer":
        return None
    return {
        "ports": sorted(f"{p.get('port')}/{p.get('protocol', 'TCP')}" for p in spec.get("ports") or []),
        "loadBalancerIP": spec.get("loadBalancerIP"),
        "ips": (doc.get("metadata", {}).get("annotations") or {}).get("metallb.io/loadBalancerIPs"),
        "externalTrafficPolicy": spec.get("externalTrafficPolicy"),
        "loadBalancerSourceRanges": spec.get("loadBalancerSourceRanges"),
    }


def object_view(doc):
    """The part of a security-relevant object a change is judged on."""
    kind = doc["kind"]
    if kind in RBAC:
        return {k: doc.get(k) for k in ("rules", "aggregationRule", "roleRef", "subjects")}
    if kind == "Service":
        return lb_view(doc)
    return doc.get("spec")


def hostnames(doc):
    spec = doc.get("spec") or {}
    if doc["kind"] == "Ingress":
        return sorted({r.get("host") for r in spec.get("rules") or [] if r.get("host")})
    if doc["kind"].startswith("IngressRoute"):
        return sorted({m for r in spec.get("routes") or [] for m in re.findall(r"Host(?:SNI)?\(`([^`]*)`\)", r.get("match", ""))})
    return sorted(spec.get("hostnames") or [])


def fmt_sec(v):
    if not v:
        return "none"
    if isinstance(v, list):
        return ", ".join(f"`{x}`" for x in v)
    return "yes"


def describe(key):
    app, kind, ns, name = key.split("/", 3)
    return f"`{kind} {ns}/{name}` ({app})"


def compare(base, head):
    """Returns (resource rows, security rows) of Markdown table lines."""
    res, sec = [], []

    bw = {k: workload(d) for k, d in base.items() if is_workload(d)}
    hw = {k: workload(d) for k, d in head.items() if is_workload(d)}
    fields = [("replicas", str), ("requests.cpu", fmt_cpu), ("limits.cpu", fmt_cpu),
              ("requests.memory", fmt_bytes), ("limits.memory", fmt_bytes), ("storage", fmt_bytes),
              ("schedule", lambda v: f"`{v}`"), ("suspend", str)]
    for key in sorted(bw.keys() | hw.keys()):
        b, h = bw.get(key), hw.get(key)
        if b is None or h is None:
            w = h or b
            what = "added" if b is None else "removed"
            parts = [f"{f}={fmt(w[f])}" for f, fmt in fields if f in w and w[f] is not None]
            res.append(f"| {describe(key)} | {what} | {', '.join(parts)} |")
            if h is not None:
                for flag, val in h["security"].items():
                    sec.append(f"| {describe(key)} | {flag} | new workload: {fmt_sec(val)} |")
            continue
        for f, fmt in fields:
            if f in b or f in h:
                if b.get(f) != h.get(f):
                    res.append(f"| {describe(key)} | {f} | {fmt(b.get(f))} → {fmt(h.get(f))} |")
        for flag in sorted(b["security"].keys() | h["security"].keys()):
            bv, hv = b["security"].get(flag), h["security"].get(flag)
            if bv != hv:
                sec.append(f"| {describe(key)} | {flag} | {fmt_sec(bv)} → {fmt_sec(hv)} |")

    def pvcs(objs):
        return {k: quantity(dig(d, ("spec", "resources", "requests", "storage")))
                for k, d in objs.items() if d["kind"] == "PersistentVolumeClaim"}
    bp, hp = pvcs(base), pvcs(head)
    for key in sorted(bp.keys() | hp.keys()):
        if bp.get(key) != hp.get(key) or (key in bp) != (key in hp):
            b = fmt_bytes(bp[key]) if key in bp else "absent"
            h = fmt_bytes(hp[key]) if key in hp else "absent"
            res.append(f"| {describe(key)} | storage | {b} → {h} |")

    def views(objs):
        out = {}
        for k, d in objs.items():
            if d["kind"] in RBAC or d["kind"] in ROUTES or d["kind"] == "NetworkPolicy":
                out[k] = object_view(d)
            elif d["kind"] == "Service" and lb_view(d) is not None:
                out[k] = lb_view(d)
        return out
    bv, hv = views(base), views(head)
    for key in sorted(bv.keys() | hv.keys()):
        kind = key.split("/")[1]
        label = {"Service": "LoadBalancer Service", "NetworkPolicy": "NetworkPolicy"}.get(
            kind, "RBAC" if kind in RBAC else "route")
        if key not in bv:
            what = "added"
        elif key not in hv:
            what = "removed"
        elif bv[key] != hv[key]:
            what = "changed"
        else:
            continue
        if kind in ROUTES:
            doc = head.get(key) or base.get(key)
            what += f" (hosts: {', '.join(hostnames(doc)) or 'none'})"
        if kind == "Service":
            # A Service that turned into, or stopped being, a LoadBalancer.
            if what == "added" and key in base:
                what = "now type LoadBalancer"
            elif what == "removed" and key in head:
                what = "no longer type LoadBalancer"
            view = hv.get(key) or bv.get(key)
            what += f" (ports: {', '.join(view['ports'])})"
        sec.append(f"| {describe(key)} | {label} | {what} |")
    return res, sec


def report(res, sec):
    out = [MARKER, "### Resource and security impact", ""]
    if not res and not sec:
        out.append("No change to resource reservations, storage, workloads, CronJob schedules or the "
                   "security settings this job checks, so it passes.")
    else:
        out.append("This PR changes resource reservations or security settings, so this check fails and "
                   "the user merges it.")
    out += ["", "Requests and limits are what the scheduler reserves and the most a container may use, not "
            "what it actually uses: an image upgrade that changes real CPU, memory or disk use passes this "
            "check. Totals are per pod times replicas (DaemonSets: per node)."]
    if res:
        out += ["", "#### Resources", "", "| Workload | Field | Change |", "|---|---|---|", *res]
    if sec:
        out += ["", "#### Security", "", "| Object | What | Change |", "|---|---|---|", *sec]
    return "\n".join(out) + "\n"


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__.strip().splitlines()[-1])
    res, sec = compare(load(sys.argv[1]), load(sys.argv[2]))
    sys.stdout.write(report(res, sec))
    sys.exit(1 if res or sec else 0)


if __name__ == "__main__":
    main()
