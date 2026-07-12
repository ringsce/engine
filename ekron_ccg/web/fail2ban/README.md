# fail2ban integration

Two layers of defense against login/2FA brute-forcing:

1. **App-level account lockout** (`AuthController::login()`) - after 3 failed
   attempts of the same type (password, or 2FA code) for the same email
   within 15 minutes, the app itself rejects further attempts of that type
   with a 429, regardless of which IP they come from.
2. **IP-level ban via fail2ban** (this directory) - every rejected
   attempt, including ones the app already blocked for being over the
   account-lockout threshold, is logged to `web/logs/auth.log` by
   `App\Services\SecurityLogger::authFailure()`. fail2ban watches that file
   and bans the *source IP* at the firewall after the same 3-strikes/15-min
   threshold, so a single attacker hammering many different accounts (or
   repeatedly hitting one that's already locked) gets cut off from the
   server entirely, not just rejected by the app.

This directory is **not installed or active anywhere** - it's shipped as
config to deploy on the real server. It is deliberately not touched on the
shared local Mac this was developed on, since fail2ban is a system-wide
tool that would affect every other site hosted there, not just this one.

## Installing on the production server (Linux + iptables)

1. Install fail2ban if it isn't already (`apt install fail2ban` /
   `yum install fail2ban`, etc).
2. Copy the filter and jail:
   ```bash
   cp filter.d/ekron-ccg-auth.conf /etc/fail2ban/filter.d/
   cp jail.d/ekron-ccg-auth.conf /etc/fail2ban/jail.d/
   ```
3. Edit the copied jail's `logpath` to the real absolute path of
   `web/logs/auth.log` on that server.
4. Make sure `web/logs/` exists and is writable by whatever user PHP runs
   as (it's auto-created on first failure by `SecurityLogger`, but confirm
   the web server user can create it, or pre-create it with the right
   owner).
5. Reload fail2ban and confirm the jail is active:
   ```bash
   fail2ban-client reload
   fail2ban-client status ekron-ccg-auth
   ```
6. Trigger a few deliberate failed logins and confirm they show up:
   ```bash
   fail2ban-client status ekron-ccg-auth
   tail -f web/logs/auth.log
   ```

## macOS / BSD (pf instead of iptables)

If the production server is macOS or another pf-based BSD instead of
Linux, swap the jail's `action` line for:
```
action = pf[name=ekron-ccg-auth, port="http,https"]
```
and make sure `pf` itself is enabled (`pfctl -e`) with fail2ban's anchor
included in `/etc/pf.conf` - see fail2ban's own `action.d/pf.conf` for the
exact anchor line it expects.

## Tuning

`maxretry` / `findtime` / `bantime` in the jail intentionally mirror
`AuthController::MAX_ATTEMPTS` / `LOCKOUT_WINDOW_MINUTES` (3 attempts / 15
minutes) so both layers trip at the same point. If you change one, change
the other to match, or the two layers will disagree about what counts as
abuse.
