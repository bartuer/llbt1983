# Copilot account that successfully authenticates this CLI

MEASURED 2026-10-03 on helix. This records identity metadata only. No
OAuth or Copilot token value is included.

## Result

The working Copilot CLI login is the GitHub.com account
`bazhou_microsoft`, not a GitHub Enterprise Server account:

| field | measured value |
|---|---|
| GitHub host | `https://github.com` |
| GitHub login | `bazhou_microsoft` |
| GitHub user ID | `120790650` |
| display name | `Bartuer Zhou` |
| public profile email returned by `/user` | `bazhou@microsoft.com` |
| CLI config account key | `https://github.com:bazhou_microsoft` |
| OAuth scopes | `codespace, gist, read:org, read:user, repo` |
| CLI `staffMicrosoft` | `true` |
| CLI `staffGithub` | `false` |

This is GitHub Enterprise Cloud-style access on `github.com`, not a GHE
Server hostname. Copilot authorization follows the entitlement attached
to the GitHub account.

## What the token does and does not prove

The stored GitHub OAuth token is an opaque 40-character credential, not a
JWT. It contains no readable email claim. Calling GitHub's authenticated
`GET /user` endpoint with it returned HTTP 200 and the account above.

The visible account email is therefore `bazhou@microsoft.com`. This does
not prove whether `bartuer@gmail.com` is also configured as a private or
primary email: the token lacks `user:email`, and `GET /user/emails`
returned HTTP 404. The durable identity is the login plus numeric user ID,
not either email address.

## Local configuration evidence

`~/.copilot/config.json` is JSONC. After stripping its comment lines, the
relevant non-secret fields were:

```text
lastLoggedInUser.host=https://github.com
lastLoggedInUser.login=bazhou_microsoft
loggedInUsers[0].host=https://github.com
loggedInUsers[0].login=bazhou_microsoft
copilotTokens key=https://github.com:bazhou_microsoft
authTokens key=https://github.com:bazhou_microsoft:github
```

Never copy the token value into a plan, room post, shell trace, or committed
file. Report only its account key, type, scopes, and length.

## Fleet transfer: no second login is required

MEASURED 2026-10-04 on c11. `bin/ghcp-ghe-auth.sh stage c11` copied helix's
credential over ssh/scp to the WSL tier and over stdin to `docker exec` for
the container tier. Both tiers passed a real `copilot -p` round-trip. A
subsequent authenticated `GET /user` from c11 returned the same durable
identity:

```text
login=bazhou_microsoft id=120790650 email=bazhou@microsoft.com
```

Therefore a new box does **not** need another browser login while helix's
credential remains valid:

```bash
bin/ghcp-ghe-auth.sh stage c11
```

The provisioning failure was a missing credential injection, not a failure
to install Copilot. `bin/provision-wsl.sh` deliberately accepts
`COPILOT_CONFIG=/path/to/config.json`; it cannot fetch or embed this secret.
For an already-provisioned box, `ghcp-ghe-auth.sh stage` is the repeatable
repair.

If helix's credential expires, run `bin/ghcp-ghe-auth.sh login` once on
helix. The device-code page requires human consent, and the script also
answers the CLI's plaintext-storage prompt under a PTY. Then stage that
new credential to the fleet. A config file with zero `copilotTokens` is
preferences-only and must never be distributed.

## Shared account rate: no hard 44 RPM ceiling

MEASURED 2026-10-04 with `gpt-5.6-luna` across all 31 WSL boxes. Completed
waves of 8, 16, and 32 short calls returned 56 OK, 0 HTTP 429, and 0 other
errors. The 32-call wave used every WSL box plus a second concurrent call
on helix.

The generated Copilot session logs show that all 56 requests started within
43.257 seconds. This is a burst-equivalent 77.675 requests/minute and,
more directly, proves at least 56 requests were accepted in one rolling
minute. Fifty-five calls completed in seconds. One cj04 call took 124.655
seconds but also returned OK.

This Microsoft-funded GitHub.com account therefore does not share the hard
approximately 44 RPM rejection ceiling observed in the LLM watcher. This
is a measured lower bound, not the account's ultimate ceiling.
