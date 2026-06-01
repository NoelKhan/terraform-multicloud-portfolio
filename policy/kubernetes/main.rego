# Kubernetes OPA Policy Bundle
# Deny rules enforcing security baselines for all workloads:
#   • No 'latest' image tags — ensures reproducible deployments
#   • CPU + memory resource limits required — prevents noisy-neighbour issues
#   • Containers must not run as root (runAsNonRoot: true)
#   • Privileged containers are prohibited
#   • hostPath volume mounts are prohibited
#   • Warn on missing 'app' and 'version' labels
#
# Package: kubernetes
# Compatible: OPA >= 0.55, rego.v1 syntax

package kubernetes

import rego.v1

# ─────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────

# Collect all containers (regular + init + ephemeral)
all_containers(spec) := containers if {
    regular   := object.get(spec, "containers", [])
    init      := object.get(spec, "initContainers", [])
    ephemeral := object.get(spec, "ephemeralContainers", [])
    containers := array.concat(array.concat(regular, init), ephemeral)
}

# Extract pod spec from any workload kind (Deployment, DaemonSet, etc.)
pod_spec(resource) := spec if {
    spec := resource.spec.template.spec
} else := spec if {
    spec := resource.spec   # for bare Pods
}

# ─────────────────────────────────────────────────────────────
# DENY: 'latest' image tag
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    image := container.image

    # Matches tag ':latest' or no tag at all (implicit latest)
    endswith(image, ":latest")

    msg := sprintf(
        "container '%s' uses image '%s' — pinning to 'latest' is forbidden; use an immutable digest or version tag",
        [container.name, image],
    )
}

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    image := container.image

    # No colon → no tag → implicit latest
    not contains(image, ":")

    msg := sprintf(
        "container '%s' uses image '%s' with no tag — specify an explicit version or digest",
        [container.name, image],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: Missing CPU resource limits
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    not container.resources.limits.cpu

    msg := sprintf(
        "container '%s' is missing resources.limits.cpu — set a CPU limit to prevent noisy-neighbour resource starvation",
        [container.name],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: Missing memory resource limits
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    not container.resources.limits.memory

    msg := sprintf(
        "container '%s' is missing resources.limits.memory — set a memory limit to prevent OOM cascades",
        [container.name],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: Container running as root (runAsNonRoot != true)
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]

    # Check container-level security context first, then pod-level
    container_sc  := object.get(container, "securityContext", {})
    pod_sc        := object.get(spec, "securityContext", {})
    run_non_root  := object.get(container_sc, "runAsNonRoot",
                        object.get(pod_sc, "runAsNonRoot", false))

    run_non_root != true

    msg := sprintf(
        "container '%s' does not set runAsNonRoot=true — containers must not run as UID 0",
        [container.name],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: Privileged containers
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    sc        := object.get(container, "securityContext", {})
    sc.privileged == true

    msg := sprintf(
        "container '%s' is running in privileged mode — privileged containers escape namespace isolation",
        [container.name],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: hostPath volume mounts
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    volume := object.get(spec, "volumes", [])[_]
    volume.hostPath

    msg := sprintf(
        "volume '%s' uses hostPath — hostPath mounts expose node filesystem and are forbidden; use emptyDir, PVC, or ConfigMap instead",
        [volume.name],
    )
}

# ─────────────────────────────────────────────────────────────
# DENY: allowPrivilegeEscalation
# ─────────────────────────────────────────────────────────────

deny contains msg if {
    spec := pod_spec(input)
    container := all_containers(spec)[_]
    sc        := object.get(container, "securityContext", {})

    # Missing or explicitly true = escalation allowed
    not sc.allowPrivilegeEscalation == false

    msg := sprintf(
        "container '%s' does not set allowPrivilegeEscalation=false",
        [container.name],
    )
}

# ─────────────────────────────────────────────────────────────
# WARN: Missing recommended labels
# ─────────────────────────────────────────────────────────────

warn contains msg if {
    labels := object.get(input.metadata, "labels", {})
    not labels.app

    msg := "resource is missing recommended label 'app' — required for service selectors and observability dashboards"
}

warn contains msg if {
    labels := object.get(input.metadata, "labels", {})
    not labels.version

    msg := "resource is missing recommended label 'version' — required for traffic splitting and canary deployments"
}

warn contains msg if {
    labels := object.get(input.metadata, "labels", {})
    not labels["app.kubernetes.io/managed-by"]

    msg := "resource is missing label 'app.kubernetes.io/managed-by' — helps identify IaC-managed resources"
}
