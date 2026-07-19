# Kubernetes Disaster Recovery — Velero Backup & Restore, Actually Tested

Answers "have you ever actually tested a restore?" with evidence instead
of a guess. This repo:

1. Deploys a stateful app (Postgres + PVC) into a Kubernetes cluster
2. Backs it up with [Velero](https://velero.io/)
3. **Deletes the entire cluster** (not just a namespace — the whole thing)
4. Spins up a **brand new** cluster and restores into it
5. Verifies the actual data survived (not just "pods are Running")
6. Records real timing for every step

Everything runs on [kind](https://kind.sigs.k8s.io/) (Kubernetes-in-Docker),
so it needs no cloud account, no AWS bill, no real S3 — just Docker.

## ⚠️ Testing status — read this before you push

I built this using well-documented, standard patterns for Velero + kind +
MinIO, but **I was not able to run it end-to-end myself** — the environment
I built it in has no Docker/Kubernetes available. Unlike a plain script,
this involves real container orchestration timing and networking, which is
much harder to get 100% right blind than a Terraform or Python project.

**What this means practically:** run `scripts/run-full-dr-test.sh` on your
own machine (or let the GitHub Actions workflow run it) before you present
this as working. If something fails, the error will be specific (a pod
name, a timeout, a phase) — paste it back and it's very fixable. Treat the
first run as a debugging session, not a guaranteed one-shot success. This
is genuinely how real DR tooling gets hardened, so if you do need to fix
something, that's itself a legitimate story for an interview: "I built
this, hit X in CI, and fixed it by Y."

## Requirements to run locally

- Docker
- [kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation) (auto-installed by the scripts if missing)
- `kubectl`
- The [Velero CLI](https://velero.io/docs/main/basic-install/) (auto-installed by the scripts if missing)

## Quickstart

```bash
git clone https://github.com/<your-username>/k8s-dr-backup-restore.git
cd k8s-dr-backup-restore/scripts
./run-full-dr-test.sh
```

This runs all 8 steps back to back and prints a timing summary at the end:

```
Backup (dr-demo-backup-...): 14s
Restore (dr-demo-restore-...): 42s
TOTAL disaster-to-restored (cluster create + minio + velero + restore): 118s
```

(Your numbers will differ — that's the point, they're real.)

To clean up everything (both clusters, local state):
```bash
./cleanup.sh
```

## Repo layout

```
kind/cluster-config.yaml     # kind cluster config with the hostPath mount
                              # that lets backup storage survive cluster deletion
manifests/
  minio/minio.yaml            # off-cluster S3-compatible backup target
  sample-app/postgres.yaml    # the stateful app being protected
scripts/
  01-create-cluster.sh        # create the "production" cluster
  02-install-minio.sh         # deploy backup storage target
  03-install-velero.sh        # install Velero w/ node-agent (fs-backup)
  04-deploy-sample-app.sh     # deploy Postgres, seed a unique marker row
  05-backup.sh                # timed Velero backup
  06-simulate-disaster.sh     # delete the ENTIRE cluster
  07-restore.sh               # fresh cluster + Velero + timed restore
  08-verify.sh                # confirm the marker row actually survived
  run-full-dr-test.sh         # runs all of the above in sequence
  cleanup.sh                  # tear down everything
docs/dr-runbook.md            # the written runbook — read this too
.github/workflows/dr-test.yml # runs the real thing on every push (GH
                                # runners have Docker, so this is a real
                                # end-to-end test, not a mock)
```

## Running it step by step (instead of all at once)

Useful for understanding each phase, or debugging a specific step:

```bash
cd scripts
./01-create-cluster.sh
./02-install-minio.sh
./03-install-velero.sh
./04-deploy-sample-app.sh
./05-backup.sh
./06-simulate-disaster.sh
./07-restore.sh
./08-verify.sh
```

## Interview talking points

- **"Have you tested a restore?"** Yes — into a genuinely fresh cluster,
  not the same one, with a written timing log and a data-integrity check
  that's more than "the pod started." `docs/dr-runbook.md` has the
  detail and the known limitations.
- **Why delete the whole cluster instead of just the namespace?**
  Restoring a namespace back into the same cluster doesn't prove your
  backup storage or restore process is independent of that cluster's
  state (etcd, CRDs, RBAC, whatever). Deleting everything and restoring
  into a brand-new cluster is a strictly harder, more honest test.
- **Why check a specific database row instead of just pod status?**
  A pod reaching `Running` proves the container started — it says
  nothing about whether the actual bytes on the volume are correct.
  Checking a known value written before the disaster is the difference
  between "looks recovered" and "is provably recovered."
- **Why MinIO instead of real AWS S3?** So this is runnable by anyone,
  free, in CI, without cloud credentials — while still exercising the
  exact same Velero AWS-provider code path real S3 usage would (MinIO
  implements the S3 API). Swapping the `--backup-location-config` in
  `03-install-velero.sh` to point at real S3 is a one-line change.
- **What would you change for a real production database?** Add
  Velero pre/post backup hooks to quiesce Postgres before the
  file-system backup runs, and layer WAL archiving underneath rather
  than relying on Velero as the only recovery mechanism for the
  database tier specifically — see "Known limitations" in the runbook.
