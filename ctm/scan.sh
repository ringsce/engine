#!/usr/bin/env bash
# ============================================================
# scan.sh — Full security scan for the kaytec / CTM project
# ============================================================
# Runs:
#   1. Semgrep — Pascal source + scripts + config files
#   2. Trivy   — compiled binary CVE scan
#   3. Trivy   — repo-wide secrets scan
#   4. cve-bin-tool — second-opinion CVE scan on binary
#
# Usage:
#   ./scan.sh              full scan (needs built binary in dist/)
#   ./scan.sh source       Semgrep only
#   ./scan.sh binary       Trivy + cve-bin-tool on dist/ only
#   ./scan.sh secrets      Trivy secret scan only
#   ./scan.sh install      install all tools (Debian/Ubuntu)
#   ./scan.sh ci           CI mode: exits 1 on any HIGH/CRITICAL finding
# ============================================================
set -euo pipefail

# ---- Colour output ------------------------------------------
RED='\033[0;31m';   GREEN='\033[0;32m'
YELLOW='\033[1;33'; CYAN='\033[0;36m'
BOLD='\033[1m';     NC='\033[0m'

info()    { echo -e "${CYAN}[scan]${NC} $*"; }
ok()      { echo -e "${GREEN}  ✓${NC} $*"; }
warn()    { echo -e "${YELLOW}  !${NC} $*"; }
fail()    { echo -e "${RED}  ✗${NC} $*"; }
section() { echo -e "\n${BOLD}━━━ $* ━━━${NC}\n"; }

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
DIST_DIR="${REPO_ROOT}/dist"
REPORTS_DIR="${REPO_ROOT}/security-reports"
BINARY="${DIST_DIR}/kaytec-linux-amd64"
TARGET="${1:-all}"

mkdir -p "${REPORTS_DIR}"

# ============================================================
# INSTALL
# ============================================================
if [ "${TARGET}" = "install" ]; then
  section "Installing scan tools"

  # Semgrep
  if ! command -v semgrep &>/dev/null; then
    info "Installing Semgrep..."
    pip3 install --user semgrep
    ok "Semgrep installed: $(semgrep --version)"
  else
    ok "Semgrep already installed: $(semgrep --version)"
  fi

  # Trivy
  if ! command -v trivy &>/dev/null; then
    info "Installing Trivy..."
    curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh \
      | sh -s -- -b "${HOME}/.local/bin"
    ok "Trivy installed: $(trivy --version | head -1)"
  else
    ok "Trivy already installed: $(trivy --version | head -1)"
  fi

  # cve-bin-tool
  if ! command -v cve-bin-tool &>/dev/null; then
    info "Installing cve-bin-tool..."
    pip3 install --user cve-bin-tool
    ok "cve-bin-tool installed"
  else
    ok "cve-bin-tool already installed"
  fi

  echo ""
  ok "All tools ready. Run: ./scan.sh"
  exit 0
fi

# ============================================================
# SEMGREP — Source code scan (Pascal + scripts + configs)
# ============================================================
run_semgrep() {
  section "Semgrep — Pascal source + all project files"

  if ! command -v semgrep &>/dev/null; then
    warn "Semgrep not found. Run: ./scan.sh install"
    return 0
  fi

  # ---- 1. Custom Pascal security rules ----------------------
  info "Running custom Pascal security rules (.semgrep/pascal-security.yml)..."
  semgrep scan \
    --config "${REPO_ROOT}/.semgrep/pascal-security.yml" \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.pp" \
    --include="*.ctm" \
    --include="*.kayte" \
    --include="*.kfrm" \
    --include="*.xprj" \
    --output "${REPORTS_DIR}/semgrep-pascal.json" \
    --json \
    --quiet \
    "${REPO_ROOT}" \
    || SEMGREP_EXIT=$?

  # Also print human-readable to terminal
  semgrep scan \
    --config "${REPO_ROOT}/.semgrep/pascal-security.yml" \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.pp" \
    --include="*.ctm" \
    --include="*.kayte" \
    --include="*.kfrm" \
    --include="*.xprj" \
    "${REPO_ROOT}" \
    || true

  ok "Pascal rules done → ${REPORTS_DIR}/semgrep-pascal.json"

  # ---- 2. Generic secrets ruleset ---------------------------
  info "Running Semgrep secrets ruleset (p/secrets)..."
  semgrep scan \
    --config p/secrets \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.pp" \
    --include="*.ctm" \
    --include="*.kayte" \
    --include="*.kfrm" \
    --include="*.xprj" \
    --include="*.yml" \
    --include="*.yaml" \
    --include="*.json" \
    --output "${REPORTS_DIR}/semgrep-secrets.json" \
    --json \
    --quiet \
    "${REPO_ROOT}" \
    || true

  semgrep scan \
    --config p/secrets \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.pp" \
    "${REPO_ROOT}" \
    || true

  ok "Secrets scan done → ${REPORTS_DIR}/semgrep-secrets.json"

  # ---- 3. OWASP Top 10 generic ruleset ----------------------
  info "Running OWASP Top-10 ruleset..."
  semgrep scan \
    --config p/owasp-top-ten \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.pp" \
    --output "${REPORTS_DIR}/semgrep-owasp.json" \
    --json \
    --quiet \
    "${REPO_ROOT}" \
    || true

  ok "OWASP scan done → ${REPORTS_DIR}/semgrep-owasp.json"

  # ---- 4. GitHub Actions / CI misconfig ---------------------
  info "Running CI/CD security rules..."
  semgrep scan \
    --config p/github-actions \
    --include="*.yml" \
    --include="*.yaml" \
    --output "${REPORTS_DIR}/semgrep-cicd.json" \
    --json \
    --quiet \
    "${REPO_ROOT}" \
    || true

  ok "CI/CD scan done → ${REPORTS_DIR}/semgrep-cicd.json"

  # ---- 5. SARIF output for GitHub Code Scanning -------------
  info "Generating SARIF report for GitHub Code Scanning..."
  semgrep scan \
    --config "${REPO_ROOT}/.semgrep/pascal-security.yml" \
    --config p/secrets \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.ctm" \
    --include="*.kayte" \
    --include="*.kfrm" \
    --include="*.xprj" \
    --output "${REPORTS_DIR}/semgrep-results.sarif" \
    --sarif \
    --quiet \
    "${REPO_ROOT}" \
    || true

  ok "SARIF report → ${REPORTS_DIR}/semgrep-results.sarif"
}

# ============================================================
# TRIVY — Binary CVE scan + repo secrets
# ============================================================
run_trivy() {
  section "Trivy — CVE + secrets scan"

  if ! command -v trivy &>/dev/null; then
    warn "Trivy not found. Run: ./scan.sh install"
    return 0
  fi

  # Update vulnerability database
  info "Updating Trivy vulnerability database..."
  trivy image --download-db-only --quiet 2>/dev/null || true

  # ---- Compiled binary CVE scan -----------------------------
  if [ -f "${BINARY}" ]; then
    info "Scanning compiled binary: ${BINARY}"

    # Table output (readable)
    trivy fs \
      --scanners vuln \
      --severity HIGH,CRITICAL \
      "${BINARY}" \
      || true

    # JSON report
    trivy fs \
      --scanners vuln \
      --format json \
      --output "${REPORTS_DIR}/trivy-binary-cve.json" \
      --quiet \
      "${BINARY}" \
      || true

    ok "Binary CVE scan done → ${REPORTS_DIR}/trivy-binary-cve.json"

    # SBOM (CycloneDX)
    info "Generating SBOM for binary..."
    trivy fs \
      --format cyclonedx \
      --output "${REPORTS_DIR}/sbom-cyclonedx.json" \
      --quiet \
      "${BINARY}" \
      || true
    ok "SBOM → ${REPORTS_DIR}/sbom-cyclonedx.json"
  else
    warn "Binary not found at ${BINARY} — skipping binary CVE scan."
    warn "Build first with:  make linux-amd64"
  fi

  # ---- Repo-wide scan: secrets + misconfig ------------------
  info "Scanning entire repo for secrets and misconfigurations..."

  trivy fs \
    --scanners secret,misconfig \
    --severity HIGH,CRITICAL \
    "${REPO_ROOT}" \
    || true

  trivy fs \
    --scanners secret,misconfig \
    --format json \
    --output "${REPORTS_DIR}/trivy-repo-secrets.json" \
    --quiet \
    "${REPO_ROOT}" \
    || true

  ok "Repo secrets/misconfig scan done → ${REPORTS_DIR}/trivy-repo-secrets.json"

  # ---- SARIF for GitHub ----------------------------------
  trivy fs \
    --scanners vuln,secret,misconfig \
    --format sarif \
    --output "${REPORTS_DIR}/trivy-results.sarif" \
    --quiet \
    "${REPO_ROOT}" \
    || true

  ok "Trivy SARIF → ${REPORTS_DIR}/trivy-results.sarif"
}

# ============================================================
# cve-bin-tool — second-opinion CVE scan
# ============================================================
run_cvebintool() {
  section "cve-bin-tool — NVD/OSV/RedHat CVE scan"

  if ! command -v cve-bin-tool &>/dev/null; then
    warn "cve-bin-tool not found. Run: ./scan.sh install"
    return 0
  fi

  if [ ! -f "${BINARY}" ]; then
    warn "Binary not found at ${BINARY} — skipping."
    return 0
  fi

  info "Scanning ${BINARY}..."

  # Console summary
  cve-bin-tool "${BINARY}" || true

  # JSON report
  cve-bin-tool \
    --format json \
    --output-file "${REPORTS_DIR}/cve-bin-tool-report.json" \
    "${BINARY}" \
    || true

  # HTML report
  cve-bin-tool \
    --format html \
    --output-file "${REPORTS_DIR}/cve-bin-tool-report.html" \
    "${BINARY}" \
    || true

  ok "cve-bin-tool reports → ${REPORTS_DIR}/cve-bin-tool-report.{json,html}"
}

# ============================================================
# Summarise all reports
# ============================================================
print_summary() {
  section "Security scan summary"

  echo "Reports written to: ${REPORTS_DIR}/"
  echo ""
  ls -lh "${REPORTS_DIR}/" 2>/dev/null || true
  echo ""

  # Count Semgrep findings by severity
  if command -v python3 &>/dev/null && [ -f "${REPORTS_DIR}/semgrep-pascal.json" ]; then
    python3 - <<PYEOF
import json, sys

def count_findings(path, label):
    try:
        with open(path) as f:
            data = json.load(f)
        results = data.get('results', [])
        sev = {}
        for r in results:
            s = r.get('extra', {}).get('severity', 'UNKNOWN')
            sev[s] = sev.get(s, 0) + 1
        total = sum(sev.values())
        if total:
            print(f"  {label}: {total} findings  {sev}")
        else:
            print(f"  {label}: no findings ✓")
    except Exception as e:
        print(f"  {label}: could not parse report ({e})")

count_findings("${REPORTS_DIR}/semgrep-pascal.json",  "Semgrep Pascal")
count_findings("${REPORTS_DIR}/semgrep-secrets.json", "Semgrep secrets")
count_findings("${REPORTS_DIR}/semgrep-owasp.json",   "Semgrep OWASP")
PYEOF
  fi

  echo ""
  echo "Next steps:"
  echo "  • Open security-reports/cve-bin-tool-report.html in a browser"
  echo "  • Upload security-reports/semgrep-results.sarif to GitHub Code Scanning"
  echo "  • Upload security-reports/trivy-results.sarif  to GitHub Code Scanning"
  echo "  • Review security-reports/sbom-cyclonedx.json for supply chain audit"
}

# ============================================================
# CI mode — fail on any HIGH/CRITICAL Semgrep finding
# ============================================================
run_ci() {
  section "CI mode — fail on HIGH/CRITICAL"

  local EXIT=0

  semgrep scan \
    --config "${REPO_ROOT}/.semgrep/pascal-security.yml" \
    --config p/secrets \
    --include="*.pas" \
    --include="*.lpr" \
    --include="*.ctm" \
    --include="*.kayte" \
    --include="*.kfrm" \
    --include="*.xprj" \
    --error \
    "${REPO_ROOT}" \
    || EXIT=$?

  if [ -f "${BINARY}" ]; then
    trivy fs --scanners vuln --severity CRITICAL --exit-code 1 "${BINARY}" || EXIT=$?
  fi

  if [ $EXIT -ne 0 ]; then
    fail "Security scan FAILED — HIGH/CRITICAL findings detected."
    exit 1
  else
    ok "Security scan PASSED — no HIGH/CRITICAL findings."
  fi
}

# ============================================================
# Dispatch
# ============================================================
case "${TARGET}" in
  all)
    run_semgrep
    run_trivy
    run_cvebintool
    print_summary
    ;;
  source|semgrep)
    run_semgrep
    print_summary
    ;;
  binary|trivy)
    run_trivy
    run_cvebintool
    print_summary
    ;;
  secrets)
    section "Trivy — secrets only"
    trivy fs --scanners secret "${REPO_ROOT}" || true
    ;;
  ci)
    run_ci
    ;;
  install)
    : # handled above
    ;;
  *)
    echo "Usage: $0 [all|source|binary|secrets|ci|install]"
    exit 1
    ;;
esac
