param(
    [string]$BaseUrl = "https://127.0.0.1"
)

$ErrorActionPreference = "Stop"

# Trust self-signed TLS cert for local/IP-based testing
add-type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllSecurityCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(ServicePoint srvPoint, X509Certificate certificate, WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllSecurityCertsPolicy
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
[System.Net.ServicePointManager]::DefaultConnectionLimit = 50

function Get-HttpStatus([string]$Url) {
    try {
        $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -MaximumRedirection 0
        return [int]$resp.StatusCode
    } catch [System.Net.WebException] {
        if ($_.Exception.Response) {
            return [int]$_.Exception.Response.StatusCode
        }
        throw
    }
}

Write-Host "[1/6] Checking security headers on HTTPS / ..."
$rootResp = Invoke-WebRequest -Uri "$BaseUrl/" -UseBasicParsing
foreach ($hdr in @("Strict-Transport-Security", "X-Frame-Options", "X-Content-Type-Options", "Referrer-Policy")) {
    if (-not $rootResp.Headers[$hdr]) {
        throw "Missing required security header: $hdr"
    }
}
Write-Host "  PASS: All 4 security headers present (HSTS, XFO, XCTO, Referrer-Policy)"

Write-Host "[2/6] Firing SQL Injection probe against OWASP ModSecurity CRS WAF..."
$sqliCode = Get-HttpStatus "$BaseUrl/api/events?id=1'%20OR%20'1'='1"
if ($sqliCode -ne 403) { throw "Expected WAF 403 on SQLi probe, got $sqliCode" }
Write-Host "  PASS: SQLi probe blocked (HTTP 403)"

Write-Host "[3/6] Firing Path Traversal / LFI probe against OWASP ModSecurity CRS WAF..."
$lfiCode = Get-HttpStatus "$BaseUrl/api/events?file=../../../../etc/passwd"
if ($lfiCode -ne 403) { throw "Expected WAF 403 on Path Traversal probe, got $lfiCode" }
Write-Host "  PASS: Path Traversal probe blocked (HTTP 403)"

Write-Host "[4/6] Firing Reflected XSS probe against OWASP ModSecurity CRS WAF..."
$xssCode = Get-HttpStatus "$BaseUrl/api/events?q=%3Cscript%3Ealert(1)%3C/script%3E"
if ($xssCode -ne 403) { throw "Expected WAF 403 on XSS probe, got $xssCode" }
Write-Host "  PASS: XSS probe blocked (HTTP 403)"

Write-Host "[5/6] Verifying internal /metrics endpoint cannot be scraped externally..."
$metricsCode = Get-HttpStatus "$BaseUrl/metrics"
if ($metricsCode -ne 403) { throw "Expected 403 on external /metrics, got $metricsCode" }
Write-Host "  PASS: /metrics blocked externally (HTTP 403)"

Write-Host "[6/6] Verifying Nginx rate limiting triggers HTTP 429 on concurrent burst..."
$tasks = @()
for ($i = 0; $i -lt 35; $i++) {
    $req = [System.Net.HttpWebRequest]::Create("$BaseUrl/")
    $req.Method = "GET"
    $tasks += $req.GetResponseAsync()
}
$count429 = 0
foreach ($t in $tasks) {
    try {
        $resp = $t.GetAwaiter().GetResult()
        $resp.Close()
    } catch {
        $ex = $_.Exception
        if ($ex.InnerException) { $ex = $ex.InnerException }
        if ($ex -is [System.Net.WebException] -and $ex.Response) {
            if ([int]$ex.Response.StatusCode -eq 429) { $count429++ }
            $ex.Response.Close()
        }
    }
}
if ($count429 -lt 1) { throw "Expected at least one HTTP 429 during 35-request concurrent burst" }
Write-Host "  PASS: Nginx rate limiter enforced ($count429 of 35 concurrent requests returned HTTP 429)"

Write-Host "`nALL 6 SECURITY & WAF TESTS PASSED."
