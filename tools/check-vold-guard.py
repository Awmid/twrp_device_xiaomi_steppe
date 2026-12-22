#!/usr/bin/env python3
"""Build-time guard for the OrangeFox keystore/KeyMint handling (called by tools/fox-build.sh).

usage: check-vold-guard.py <system/vold dir> <keystore2.rc files...>

Invariants checked on ACTIVE code only (// and /* */ comments are stripped first, string literals are kept,
so a comment or a dead branch can neither satisfy a positive check nor trigger a negative one):

 1. KeyStorage.cpp has no active commit path for upgraded blobs (CommitUpgradedKey, ScheduleKeyCommit,
    IsKeyCommitPending, a DeferredCommitKeystoreKeys() definition) and no active write/rename/open that
    mentions keymaster_key_blob_upgraded.
 2. KeyStorage.cpp either leaves upgraded blobs in memory (TWRP "the on-disk blob is left unchanged")
    or redirects upgraded_blob_file into /tmp/ (OrangeFox fox_16.0).
 3. Decrypt.cpp copies /data/misc/keystore/persistent.sqlite to /tmp/misc/keystore/persistent.sqlite
    (OrangeFox copySqliteDb() or TWRP backupDatabase(src, dst)).
 4. Every active `service keystore2` line in the given rc files uses /tmp/misc/keystore as its data dir
    (that is what makes keystore2 run on the copy instead of the real database).

What it does NOT prove: it inspects userspace source only. If the TA answers KEY_REQUIRES_UPGRADE (-62) the
KeyMint upgrade itself still happens inside the TEE; nothing here can see or prevent that. The protection
against that case is exact-match patch levels (TW_OVERRIDE_SYSTEM_PROPS), not this check.
"""
import os
import re
import sys


def strip_comments(src):
    """Remove // and /* */ comments; keep string/char literals (and raw strings) untouched."""
    out, i, n, quote = [], 0, len(src), None
    while i < n:
        c = src[i]
        d = src[i + 1] if i + 1 < n else ''
        if quote is None:
            if c == '/' and d == '/':
                while i < n and src[i] != '\n':
                    i += 1
                continue
            if c == '/' and d == '*':
                i += 2
                while i < n - 1 and not (src[i] == '*' and src[i + 1] == '/'):
                    out.append('\n' if src[i] == '\n' else ' ')
                    i += 1
                i += 2
                out.append(' ')
                continue
            if c == 'R' and d == '"':
                m = re.match(r'R"([^(\s]*)\(', src[i:])
                if m:
                    end = src.find(')' + m.group(1) + '"', i + m.end())
                    if end != -1:
                        stop = end + len(m.group(1)) + 2
                        out.append(src[i:stop])
                        i = stop
                        continue
            if c in '"\'':
                quote = c
            out.append(c)
            i += 1
        else:
            out.append(c)
            if c == '\\' and i + 1 < n:
                out.append(src[i + 1])
                i += 2
                continue
            if c == quote:
                quote = None
            i += 1
    return ''.join(out)


def statements(code):
    """Split comment-free C++ at top-level ';' (a ';' inside a string/char literal does not count)."""
    out, cur, quote, i, n = [], [], None, 0, len(code)
    while i < n:
        c = code[i]
        cur.append(c)
        if quote is None:
            if c in '"\'':
                quote = c
            elif c == ';':
                out.append(''.join(cur))
                cur = []
        else:
            if c == '\\' and i + 1 < n:
                cur.append(code[i + 1])
                i += 1
            elif c == quote:
                quote = None
        i += 1
    out.append(''.join(cur))
    return out


def read(path):
    with open(path, errors='replace') as f:
        return f.read()


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    vold, rcs = argv[1], argv[2:]
    ks_path, dec_path = os.path.join(vold, 'KeyStorage.cpp'), os.path.join(vold, 'Decrypt.cpp')
    problems = []
    for p in (ks_path, dec_path, *rcs):
        if not os.path.isfile(p):
            problems.append('missing file: %s' % p)
    if problems:
        print('vold check FAILED:\n  ' + '\n  '.join(problems))
        return 1

    ks, dec = strip_comments(read(ks_path)), strip_comments(read(dec_path))

    ks_stmts = statements(ks)
    twrp_in_memory = any(re.search(r'\bLOG\s*\(\s*\w+\s*\)\s*<<', st) and 'the on-disk blob is left unchanged' in st
                         for st in ks_stmts)
    fox_tmp_redirect = (
        re.search(r'std::string\s+temp_dir\s*=\s*"/tmp/"\s*\+\s*blob_dir\s*\+\s*"/"\s*;', ks)
        and re.search(r'auto\s+upgraded_blob_file\s*=\s*temp_dir\s*\+\s*kFn_keymaster_key_blob\s*;', ks)
    )
    if not (twrp_in_memory or fox_tmp_redirect):
        problems.append('%s: neither TWRP in-memory guard nor OrangeFox /tmp/keymaster_key_blob redirect found'
                        % ks_path)
    if re.search(r'CommitUpgradedKey|ScheduleKeyCommit\s*\(|IsKeyCommitPending\s*\('
                 r'|DeferredCommitKeystoreKeys\s*\(\s*\)\s*\{', ks):
        problems.append('%s: active code that commits upgraded KeyMint blobs' % ks_path)
    if any(re.search(r'\b(writeStringToFile|WriteStringToFile|rename|renameat|fopen|open|creat)\s*\(', st)
           and ('kFn_keymaster_key_blob_upgraded' in st or 'keymaster_key_blob_upgraded' in st)
           for st in ks_stmts):
        problems.append('%s: active write/rename/open involving keymaster_key_blob_upgraded' % ks_path)
    if not fox_tmp_redirect and any(
            re.search(r'\b(writeStringToFile|WriteStringToFile|rename|renameat|fopen|open|creat)\s*\(', st)
            and 'upgraded' in st for st in ks_stmts):
        problems.append('%s: active write/rename/open involving an "upgraded" blob file' % ks_path)

    twrp_db_copy = (
        re.search(r'const\s+std::string\s+src\s*=\s*"/data/misc/keystore/persistent\.sqlite"\s*;', dec)
        and re.search(r'const\s+std::string\s+dst\s*=\s*"/tmp/misc/keystore/persistent\.sqlite"\s*;', dec)
        and re.search(r'backupDatabase\s*\(\s*src\s*,\s*dst\s*\)', dec)
    )
    fox_db_copy = (
        re.search(r'std::string\s+keystore_path\s*=\s*"/tmp/misc/keystore/"\s*;', dec)
        and re.search(r'std::string\s+dst\s*=\s*keystore_path\s*\+\s*"persistent\.sqlite"\s*;', dec)
        and re.search(r'std::string\s+src\s*=\s*"/data/misc/keystore/persistent\.sqlite"\s*;', dec)
    )
    if not (twrp_db_copy or fox_db_copy):
        problems.append('%s: no active copy from /data/misc/keystore/persistent.sqlite to '
                        '/tmp/misc/keystore/persistent.sqlite' % dec_path)

    for rc in rcs:
        lines = [l.strip() for l in read(rc).splitlines() if not l.lstrip().startswith('#')]
        services = [l for l in lines if re.match(r'service\s+keystore2\s', l)]
        if not services:
            problems.append('%s: no active "service keystore2" line' % rc)
        for line in services:
            if not re.search(r'\s/tmp/misc/keystore(\s|$)', line):
                problems.append('%s: keystore2 does not use /tmp/misc/keystore: %s' % (rc, line))

    if problems:
        print('vold check FAILED:\n  ' + '\n  '.join(problems))
        return 1
    print('vold check: upgraded KeyMint blobs are not persisted; keystore2 runs on /tmp/misc/keystore')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
