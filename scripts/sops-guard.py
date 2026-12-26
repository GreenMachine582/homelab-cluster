#!/usr/bin/env python3
"""Fail if a secret could reach git unencrypted, or encrypted the wrong way.

Checks every file git tracks (`git ls-files`), or the paths given:

  - Each *.sops.yaml is fully encrypted: a sops block with a mac, the repo's
    encrypted_regex, age recipients and no other key type, and every value
    under data and stringData an ENC[AES256_GCM,...] string.
  - Each age recipient, in those files and in .sops.yaml, is post-quantum
    (age1pq1...). LEGACY_RECIPIENTS lists the classical key the files use
    until they are re-encrypted; nothing else classical is accepted.
  - No Secret outside a *.sops.yaml, and no kustomize secretGenerator.
  - No private keys or cluster credentials: age identities, PEM private
    keys, *.agekey, keys.txt, kubeconfig, admin.conf.

Used by .github/workflows/sops-guard.yml and the pre-commit hook in
.pre-commit-config.yaml. See docs/SECRETS.md.

Usage:
  python3 scripts/sops-guard.py            # every tracked file
  python3 scripts/sops-guard.py FILE...    # just these
"""

import re
import subprocess
import sys
from pathlib import PurePosixPath

import yaml

# Classical X25519 recipient the cluster files are encrypted to today.
# Remove it once every file is re-encrypted to post-quantum keys; from then
# on only age1pq1 recipients pass.
LEGACY_RECIPIENTS = {
    "age19k96we2u9cytex9zru4r0yaskqc88aryvh2mw5d7m2etjqschevqgyvrs5",
}

ENCRYPTED_REGEX = "^(data|stringData)$"
SOPS_CONFIG = ".sops.yaml"
ENC_VALUE = re.compile(r"^ENC\[AES256_GCM,data:.*,type:\w+\]$", re.DOTALL)
PQ_RECIPIENT = re.compile(r"^age1pq1[0-9a-z]+$")
# Key types other than age. Any of them adds a way to decrypt the file.
OTHER_KEY_TYPES = ("pgp", "kms", "gcp_kms", "azure_kv", "hc_vault", "shamir_threshold", "key_groups")
# Ways to leave part of a file in plaintext.
PLAINTEXT_OPTIONS = ("unencrypted_suffix", "unencrypted_regex", "unencrypted_comment_regex", "encrypted_suffix",
                     "encrypted_comment_regex")

AGE_IDENTITY = re.compile(r"AGE-SECRET-KEY-(PQ-)?1[0-9A-Z]{20,}")
PEM_PRIVATE_KEY = re.compile(r"-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----")
FORBIDDEN_NAMES = re.compile(r"(^|/)(keys\.txt|age\.key|[^/]*\.agekey|kubeconfig|[^/]*\.kubeconfig|admin\.conf)$")

errors = []


def error(path, msg):
    errors.append(msg)
    print(f"::error file={path}::{path}: {msg}")


def tracked_files():
    out = subprocess.run(["git", "ls-files", "-z"], check=True, capture_output=True).stdout
    return [p for p in out.decode().split("\0") if p]


def is_sops_file(path):
    name = PurePosixPath(path).name
    return name != SOPS_CONFIG and (name.endswith(".sops.yaml") or name.endswith(".sops.yml"))


def check_recipient(path, recipient):
    if recipient in LEGACY_RECIPIENTS or PQ_RECIPIENT.match(recipient):
        return
    error(path, f"age recipient {recipient} is not post-quantum (age1pq1...); "
                "one classical recipient weakens the whole file")


def leaves(node, where):
    if isinstance(node, dict):
        for key, value in node.items():
            yield from leaves(value, f"{where}.{key}")
    elif isinstance(node, list):
        for i, value in enumerate(node):
            yield from leaves(value, f"{where}[{i}]")
    else:
        yield where, node


def check_sops_file(path, docs):
    if not docs:
        error(path, "empty; a *.sops.yaml must hold an encrypted Secret")
    for doc in docs:
        meta = doc.get("sops")
        if not isinstance(meta, dict):
            error(path, "no sops metadata: this file is not encrypted. Make it with scripts/sops-secret.sh")
            continue
        for key in ("mac", "version", "lastmodified"):
            if not meta.get(key):
                error(path, f"sops metadata has no {key}")
        if meta.get("mac") and not ENC_VALUE.match(str(meta["mac"])):
            error(path, "sops mac is not encrypted")
        if meta.get("encrypted_regex") != ENCRYPTED_REGEX:
            error(path, f"encrypted_regex is {meta.get('encrypted_regex')!r}, not {ENCRYPTED_REGEX!r} as in .sops.yaml")
        for key in PLAINTEXT_OPTIONS:
            if key in meta:
                error(path, f"sops metadata sets {key}, which can leave values in plaintext")
        for key in OTHER_KEY_TYPES:
            if meta.get(key):
                error(path, f"sops metadata has {key}: only age recipients are allowed")
        stanzas = meta.get("age") or []
        if not stanzas:
            error(path, "sops metadata has no age recipients")
        for stanza in stanzas:
            recipient = (stanza or {}).get("recipient", "")
            check_recipient(path, recipient)
            if "BEGIN AGE ENCRYPTED FILE" not in str((stanza or {}).get("enc", "")):
                error(path, f"age stanza for {recipient} has no encrypted data key")

        found = False
        for field in ("data", "stringData"):
            if field not in doc:
                continue
            found = True
            for where, value in leaves(doc[field], field):
                if not isinstance(value, str) or not ENC_VALUE.match(value):
                    error(path, f"{where} is not encrypted")
        if not found:
            error(path, "no data or stringData to encrypt")


def check_sops_config(path, docs):
    for doc in docs:
        for i, rule in enumerate(doc.get("creation_rules") or []):
            if rule.get("encrypted_regex") != ENCRYPTED_REGEX:
                error(path, f"creation_rules[{i}] encrypted_regex must be {ENCRYPTED_REGEX!r}")
            for key in OTHER_KEY_TYPES + PLAINTEXT_OPTIONS:
                if key in rule:
                    error(path, f"creation_rules[{i}] sets {key}: only age recipients and encrypted_regex are allowed")
            recipients = [r.strip() for r in str(rule.get("age") or "").replace("\n", ",").split(",") if r.strip()]
            if not recipients:
                error(path, f"creation_rules[{i}] has no age recipients")
            for recipient in recipients:
                check_recipient(path, recipient)


def check_manifests(path, docs):
    for doc in docs:
        kind = doc.get("kind")
        if kind == "Secret":
            name = (doc.get("metadata") or {}).get("name")
            error(path, f"Secret {name} in a plaintext file. Secrets go in *.sops.yaml (scripts/sops-secret.sh)")
        if kind == "Kustomization" and doc.get("secretGenerator"):
            error(path, "secretGenerator makes plaintext Secrets. Use a *.sops.yaml instead")


class Loader(yaml.SafeLoader):
    """SafeLoader that reads unknown tags (Authentik's !Find, !KeyOf, ...) as plain values."""


def _untagged(loader, _suffix, node):
    if isinstance(node, yaml.MappingNode):
        return loader.construct_mapping(node)
    if isinstance(node, yaml.SequenceNode):
        return loader.construct_sequence(node)
    return loader.construct_scalar(node)


Loader.add_multi_constructor("!", _untagged)


def load_yaml(path, text):
    try:
        return [d for d in yaml.load_all(text, Loader=Loader) if isinstance(d, dict)]  # noqa: S506 - SafeLoader subclass
    except yaml.YAMLError as exc:
        error(path, f"not valid YAML: {exc}")
        return None


def check(path):
    if FORBIDDEN_NAMES.search(path):
        error(path, "private keys and cluster credentials never go in git, not even encrypted")
    try:
        with open(path, "rb") as f:
            raw = f.read()
    except FileNotFoundError:
        return  # deleted in the working tree
    text = raw.decode("utf-8", errors="replace")
    if AGE_IDENTITY.search(text):
        error(path, "contains an age private key (AGE-SECRET-KEY-...)")
    if PEM_PRIVATE_KEY.search(text):
        error(path, "contains a PEM private key")

    if not path.endswith((".yaml", ".yml")):
        return
    docs = load_yaml(path, text)
    if docs is None:
        return
    if PurePosixPath(path).name == SOPS_CONFIG:
        check_sops_config(path, docs)
    elif is_sops_file(path):
        check_sops_file(path, docs)
    else:
        check_manifests(path, docs)


def main():
    paths = sys.argv[1:] or tracked_files()
    sops_files = 0
    for path in paths:
        path = path.replace("\\", "/")
        sops_files += is_sops_file(path)
        check(path)
    if errors:
        print(f"sops-guard: {len(errors)} problem(s)")
        return 1
    print(f"sops-guard: ok, {len(paths)} files, {sops_files} SOPS files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
