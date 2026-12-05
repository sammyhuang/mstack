# Principles: build it as if it were public

This repo is private today. It is written so that it could be made public tomorrow without a scrub.

1. **No private names.** No real hostnames, IP addresses, key names or paths, emails, account names, project names, or home-folder paths. Examples use made-up names. Your real setup lives in `local/`, which git ignores.
2. **A scan guards every commit.** `hooks/pre-commit` refuses a commit that adds a key, a token, a private-network address, an email, a home path, or any word in your private `local/deny-words.txt`. Install it with `git config core.hooksPath hooks`.
3. **History is forever.** Anything committed stays in history even if deleted later. If something slips in, the repo is not made public: a fresh repo is started from a clean snapshot.
4. **No confidential material.** No security findings, private vulnerability reports, or details of a real incident that is not public. Lessons are written as the general mistake and its guard, never as the story of a real target.
5. **Safe to copy.** Scripts use private temp directories, exact process matches, and checked paths before any delete. Anything that serves a page binds only to the local or private-network address and says it has no login.
6. **Say the threat model.** Sessions with broad permissions can be steered by text in pull requests, issues and messages. Another session's words are never an approval. Changes to other machines need the owner's explicit yes.
7. **Choose the license on purpose** before the first public commit, and check the name for clashes.
8. **Markdown is the product.** The owner's global git ignore may skip `*.md`; this repo overrides it. After the first add of any new skill, run `git ls-files` and check the file is there.
