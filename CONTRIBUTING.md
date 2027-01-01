# 🤝 Contributing

How changes reach the cluster. Merging to `main` **is** the deploy: Flux applies `main` within a minute or two.
The same commit rules apply in [HomeLab](https://github.com/GreenMachine582/HomeLab/blob/main/CONTRIBUTING.md).
Who can do what, and who grants and removes access: [🪪 Access](docs/ACCESS.md).

**Quick links:** [🔀 Flow](#-flow) · [🔀 Branches](#-branches) · [📬 Pull requests](#-pull-requests) ·
[🚢 Releasing](#-releasing) · [✍️ Commit messages](#️-commit-messages) ·
[✅ Before opening a PR](#-before-opening-a-pr) · [🚀 After merging](#-after-merging) ·
[👥 Onboarding a co-developer](#-onboarding-a-co-developer) · [🧩 Adding a service](docs/ADDING_A_SERVICE.md) ·
[🔐 Secrets](docs/SECRETS.md)

---

## 🔀 Flow

```
branch ──► commits (signed) ──► PR to main ──► checks pass ──► merge ──► Flux reconciles ──► Discord ──► verify
```

- 🟢 **A merge deploys, a release doesn't.** Flux follows `main`, not tags. A release is a changelog entry and a `v*`
  tag marking a known-good commit; merging the release PR changes nothing in the cluster.
- ✍️ Every commit on `main` must be signed.
- 🚫 Nothing is changed with `kubectl apply`/`edit` by hand. Flux puts back anything that drifts from git.
- 🎯 One change per PR, small enough to roll back by reverting it.
- 🧰 The repo-kit sections below hold the branch, PR and release rules. `.repo-kit.toml` configures them, and
  `rk github` applies the ruleset on `main`. Edit neither those sections nor the ruleset by hand.

> [!IMPORTANT]
> **Commit and push from Windows.** Windows git signs commits with an SSH key. WSL has no signing key, so its
> commits are rejected on `main`. `git log --show-signature` reports "No signature" because no allowed-signers file
> is set. Check a commit with `git cat-file -p <sha> | grep "BEGIN SSH SIGNATURE"` instead.

---

<!-- >>> repo-kit: branches -->
## 🔀 Branches

```
feat/x ──commits──► draft PR to main ──► ready ──► checks pass ──► merge commit ──► main
```

- **`main`** is the one long-lived branch: the default branch and the base for every PR. It is protected:
  no direct push, no force-push, no deletion, and every required check must pass.
- Every change goes through a PR, merged with a **merge commit**.
- Branches are named `<type>/<short-description>` (`feat/folder-picker`, `docs/adoption`), using the commit types
  below. Each holds one topic and lives until its PR merges.
- One branch is one worktree: `rk wt start <branch>` creates both and sets the worktree up. When the PR has merged,
  `rk wt done <branch>` removes them.
<!-- <<< repo-kit: branches -->

<!-- >>> repo-kit: pull-requests -->
## 📬 Pull requests

- A PR is one topic, made of related commits. Code and the docs that describe it go in the same PR.
- Open it as a **draft**, and mark it ready when it's done. Only ready PRs are kept current by the PR bot, which
  merges the base in when it moves. Add the `wip` label to a ready PR under rework.
- Update an open PR by adding commits, or by merging its base in with `rk wt sync`. Never rebase or force-push:
  others may have the branch, or have chained a PR on it.

### Commits

PRs are merged with a merge commit, so every commit lands on `main` as written and release-please reads each one.
**Every commit** must be a [Conventional Commit](https://www.conventionalcommits.org), with a first line of at most
100 characters and a body that explains why. Merge commits are skipped by the `commits` check. `rk install --hooks` runs the same check on each
commit, before it's made.

| Type | For | In the changelog |
|---|---|---|
| `feat` | New behaviour | Yes (minor bump) |
| `fix` | Something that was broken | Yes (patch) |
| `perf` | Faster or lighter, same behaviour | Yes (patch) |
| `build` | Tooling and dependencies | Yes (patch) |
| `docs` | Documentation only | No |
| `refactor` | Restructuring with the same behaviour | No |
| `test` | Tests only | No |
| `ci` | GitHub Actions workflows | No |
| `chore` | Housekeeping that changes no behaviour | No |
| `style` | Formatting only | No |
| `revert` | Undoing an earlier commit | Yes |

A breaking change is `feat!:` (or any type with `!`), plus a `BREAKING CHANGE:` footer in that commit's body
explaining what to change.

### PR titles

PR titles are **not** Conventional Commits: write a plain sentence, such as `Add the folder picker`. The merge commit carries the title, and release-please reads a conventional line there as one more change, so a `feat: …` title would list that change twice. GitHub suggests a one-commit PR's subject as its title, so rewrite it. Release PRs (`release: …`, `chore(main): release …`) are allowed.
<!-- <<< repo-kit: pull-requests -->

<!-- >>> repo-kit: chained-prs -->
## 🔗 Several PRs at once

Small PRs are reviewed faster and conflict less. When one piece of work builds on another, chain them instead of
opening one big PR:

1. `feat/a` → a PR into `main`.
2. `rk wt start feat/b --from feat/a` → a PR with **base `feat/a`**. Its diff shows only B's commits, and the checks
   run on it as usual.
3. Merge A. GitHub deletes `feat/a` and retargets B's PR to `main` by itself. B already holds A's commits
   (merge commits keep them), so nothing conflicts and nothing needs rebasing.
4. Merge B, and so on down the chain.

Merge the chain in order, starting from the PR nearest `main`: merging B first would land A's commits with
it. To pick up a fix made in A after B was branched, merge `feat/a` into `feat/b`.
<!-- <<< repo-kit: chained-prs -->

<!-- >>> repo-kit: releasing -->
## 🚢 Releasing

Release whenever `main` is worth shipping. There's no fixed cadence, and no release branch.

1. release-please keeps **`chore(main): release X.Y.Z`** open on `main`, with the version
   bump and the new `CHANGELOG.md` section worked out from the commits merged since the last tag. It's opened by the
   `gth-release-bot` GitHub App, so the checks run on it.
2. Review the notes and merge it. That merge is the release approval: it tags `vX.Y.Z` and publishes the GitHub
   Release with the same notes. Merging a feature PR never releases anything by itself.

Never bump a version or edit a released `CHANGELOG.md` section by hand, and never move a `v*` tag: consumers pin
exact tags.
<!-- <<< repo-kit: releasing -->

---

## ✍️ Commit messages

The types and the changelog are in [Commits](#commits). In this repo:

```
type(scope): subject

Why the change was needed, and what it will do to the cluster when Flux applies it.

Co-Authored-By: …            (optional trailers)
```

- **scope** (optional): lowercase, naming the component or milestone: `cilium`, `flux`, `cloudflared`, `m4`.
- **subject**: imperative or descriptive, no trailing period. The whole first line is at most **100 characters**.
- **`!`** after the type or scope marks a breaking change, for example one that recreates a workload or needs a
  manual step: `feat(cilium)!: switch to native routing`.
- **PR titles are plain sentences**, not this format ([PR titles](#pr-titles)).

`build` is for chart and image versions and Flux's own manifests, and `perf` for resource requests and limits.

<details>
<summary><b>Examples</b></summary>

```
feat(gateway): shared Gateway with wildcard cert and HTTPS redirect (M4)
fix(cloudflared): HTTP/2 transport, liveness on /healthcheck, one replica
build(cilium): 1.20.1 -> 1.20.3
docs: runbook for adding a service behind the Gateway (M4)
```

</details>

<details>
<summary><b>The <code>commit-style</code> check</b></summary>

`.github/workflows/commit-style.yml` runs on every PR. Its `commit-style` job checks each non-merge commit in
the PR, and is a required status check, next to repo-kit's `pr-checks / commits` and `pr-checks / pr-title`. GitHub's own `Merge pull request …` commits and
`git revert`'s `Revert "…"` are exempt. Commits from before the check aren't re-checked.

To fix a bad message, do it **before pushing**: `git commit --amend` for the last commit. Once a commit is pushed,
don't rewrite it. Instead, cherry-pick the changes onto a new branch with fixed messages, open a new PR, and close
the old one.

</details>

<details>
<summary><b>The <code>public-guard</code> check</b></summary>

`.github/workflows/public-guard.yml` runs on every PR and is a required status check. It renders
`apps/prod` and `infrastructure/configs` and follows each cloudflared tunnel hostname to the namespaces it reaches.
It fails if any of them lacks PSA `restricted`, a default-deny CiliumNetworkPolicy, `automountServiceAccountToken:
false`, or the container hardening and limits. Workloads a HelmRelease renders get a warning instead. The list and
how to run it locally: [docs/ADDING_A_SERVICE.md › Before going public](docs/ADDING_A_SERVICE.md#-before-going-public).

</details>

<details>
<summary><b>The <code>manifests</code> check</b></summary>

`.github/workflows/manifests.yml` runs on every PR and is a required status check. It renders everything Flux applies
(`apps/prod`, `infrastructure/*`, `clusters/prod`) and checks it with
[kubeconform](https://github.com/yannh/kubeconform). It fails on a render error, an unknown field, a wrong type, or a
kind it has no schema for. It doesn't check a HelmRelease's `values` or what the chart renders from them.

**When it fails on a field that is right**, its pinned schemas are older than the cluster's. Update them in the workflow:
- Kubernetes: `-kubernetes-version`, when HomeLab upgrades Kubernetes. If that version is missing, move
  the `kubernetes-json-schema` commit too.
- Custom resources: the `CRDs-catalog` commit, when a chart update brings new fields.

**To run it locally**, install the kubeconform version the workflow uses. Render the folder you changed to a file, then
run kubeconform on that file with the workflow's `args`.

</details>

---

## ✅ Before opening a PR

- [ ] 🧪 Render what you changed: `kubectl kustomize apps/prod`, `infrastructure/configs`,
  `infrastructure/controllers` or `clusters/prod/flux-system`. The `manifests` check validates all four.
- [ ] 🔐 Secrets only in `*.sops.yaml`, made with `scripts/sops-secret.sh` ([docs/SECRETS.md](docs/SECRETS.md)) before
  the first commit. `.sops.yaml` encrypts `data` and `stringData` only. **Never commit a plaintext Secret, not even
  on a branch: the repo is public.** The `sops-guard` check fails a PR otherwise. To catch it before you commit:
  `pip install pre-commit && pre-commit install` (`.pre-commit-config.yaml`).
- [ ] 📒 A PR that adds or changes a `*.sops.yaml` adds or updates its entry in [docs/SECRETS.md](docs/SECRETS.md):
  what it holds, where the value comes from, and the commands to recreate it. A new secret also gets a row in the
  [rotation register](docs/SECRETS.md#️-rotation-register), which is what reminds you to replace it.
- [ ] ☁️ Anything set up by hand (Cloudflare dashboard, DNS, tunnel) is recorded in the
  [Cloudflare setup](docs/CLOUDFLARE.md#-cloudflare-setup-manual) table.
- [ ] 📌 Helm charts and images are pinned to exact versions. Renovate (`.github/renovate.json5`) opens the bumps
  and automerges minor and patch ones, weekdays 09:00–17:00 Sydney time. Updates to Authentik, cloudflared, Postgres
  and Flux, and minors of cert-manager and kube-prometheus-stack, wait for a review. To hold a version,
  give it a `packageRules` entry with an `allowedVersions` cap, `dependencyDashboardApproval: true` and a description
  saying why. The cap is the hold: approving an update in the dashboard or the Mend portal can't move past it, only a
  PR that lifts it.
- [ ] 🧩 New services follow [docs/ADDING_A_SERVICE.md](docs/ADDING_A_SERVICE.md) (layout, Gateway route, tunnel).
- [ ] 🏗️ Workloads are multi-arch and set resource requests and limits. Anything needing L7/FQDN/TLS policy or the
  Gateway selects `homelab/l7-proxy: supported`.
- [ ] 📊 For a Helm release Flux adopts or changes, the PR has the values diff against the deployed release.
  HomeLab's `cluster_status.yml` prints the deployed Cilium values.
- [ ] 📝 The PR body says what Flux will do on merge (create, upgrade, restart, prune) and how to check it.

---

## 🚀 After merging

💬 Discord's `#deploys` shows when Flux pulls the merge commit, then what each Kustomization and
HelmRelease applies, or why it failed.

<details>
<summary><b>Check by hand, or skip the poll interval</b></summary>

```bash
flux reconcile kustomization flux-system --with-source   # don't wait for the poll
flux get kustomizations                                   # all Ready at the merge commit
flux get helmreleases -A
```

</details>

Then run the checks from the PR body.

> [!WARNING]
> If something breaks, revert the PR with a new PR. Use `flux suspend` only to stop a release from being retried
> while the revert is on its way.

---

## 👥 Onboarding a co-developer

For both repos: this one and [HomeLab](https://github.com/GreenMachine582/HomeLab/blob/main/CONTRIBUTING.md#-onboarding-a-co-developer).
A co-developer works as [ACCESS.md](docs/ACCESS.md#-roles)'s Maintainer (planned there; until then, by PR only): they open PRs, and the owner reviews, merges
and runs anything against the cluster or the nodes. Adding a collaborator gives **write** access (branches, PRs,
Actions runs), and here a merge to `main` is a deploy, so the repos must meet these before the first invite.

### Before the first invite

- [ ] 🔑 **No secret a branch can reach.** A workflow pushed on any branch can read repository-level Actions secrets
  and the secrets of any environment without a branch policy. So: no repository secrets (Settings → Secrets and
  variables → Actions), and every environment limited to `main` under *Deployment branches and tags*.
- [ ] ✅ **A review on `main`.** Each repo's `repo-kit: main` ruleset requires **1 approving
  review**, with **Repository admin** as a bypass actor *for pull requests only*, so the owner can still merge their
  own PRs. Optionally, `.github/CODEOWNERS` with `* @GreenMachine582` and *Require review from Code Owners*.
  The rulesets belong to repo-kit: change them through `.repo-kit.toml`
  ([repo-kit configuration](https://github.com/GreenMachine582/repo-kit/blob/main/docs/configuration.md)) and
  `rk github apply`, since an edit made only in the GitHub UI is drift that the next apply undoes.
- [ ] 🤖 **Renovate.** With a required review, Renovate's automerge here waits for an approval, unless the Renovate
  app is a bypass actor on the ruleset.

### Inviting

Settings → Collaborators → **Add people**, in each repo they'll work on. A personal account's repos have one
collaborator role (write). With the setup above, it can't merge past the review or use the `main`-only environments.

### Their setup

- [ ] ✍️ **Signed commits** (`main` requires them): an SSH key added to GitHub as a **Signing key**
  (Settings → SSH and GPG keys), then `git config gpg.format ssh`,
  `git config user.signingkey ~/.ssh/<key>.pub` and `git config commit.gpgsign true`.
- [ ] 🛡️ `pip install pre-commit && pre-commit install`, so `sops-guard` stops a plaintext secret before it's committed.
  They make secrets with `scripts/sops-secret.sh`, which needs only the public keys in `.sops.yaml`.
- [ ] 📝 [Conventional Commits](#️-commit-messages) for every commit. [PR titles](#pr-titles) are plain
  sentences.
- [ ] 🌳 Both repos use repo-kit: `rk install --hooks` once, then `rk wt start <type>/<desc>` per change.
- [ ] 📬 PRs open as drafts, and are marked ready when done.

### What stays with the owner, and offboarding

What a Maintainer never gets (decrypting, node SSH, merging, playbook runs) is in
[ACCESS.md › Roles](docs/ACCESS.md#-roles). Removing a collaborator, and what to rotate after, is in
[ACCESS.md › Granting and removing](docs/ACCESS.md#-granting-and-removing).
