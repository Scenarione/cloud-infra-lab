param(
    [string]$BaseUrl = "https://127.0.0.1"
)

$ErrorActionPreference = "Stop"

# Allow self-signed TLS cert during local or IP-based verification
add-type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(ServicePoint srvPoint, X509Certificate certificate, WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

Write-Host "[1/5] Checking HTTP -> HTTPS 301 redirect..."
$httpUrl = $BaseUrl -replace '^https://', 'http://'
try {
    $req = [System.Net.HttpWebRequest]::Create($httpUrl)
    $req.AllowAutoRedirect = $false
    $resp = $req.GetResponse()
    $code = [int]$resp.StatusCode
    $resp.Close()
} catch [System.Net.WebException] {
    $code = [int]$_.Exception.Response.StatusCode
}
if ($code -ne 301) { throw "Expected 301 redirect on HTTP, got $code" }
Write-Host "  PASS: HTTP returned 301"

Write-Host "[2/5] Checking HTTPS /healthz (FastAPI -> PostgreSQL)..."
$health = Invoke-RestMethod -Uri "$BaseUrl/healthz" -Method Get
if ($health.status -ne "ok" -or $health.database -ne "connected") {
    throw "Healthcheck failed: $($health | ConvertTo-Json -Compress)"
}
Write-Host "  PASS: $($health | ConvertTo-Json -Compress)"

Write-Host "[3/5] Verifying /metrics is blocked publicly (403)..."
$metricsCode = 0
try {
    Invoke-WebRequest -Uri "$BaseUrl/metrics" -UseBasicParsing | Out-Null
} catch [System.Net.WebException] {
    $metricsCode = [int]$_.Exception.Response.StatusCode
}
if ($metricsCode -ne 403) { throw "Expected 403 on public /metrics, got $metricsCode" }
Write-Host "  PASS: /metrics returned 403 externally"

Write-Host "[4/5] Testing stateful POST + GET /api/events against PostgreSQL..."
$body = @{
    source   = "smoke-test"
    severity = "info"
    message  = "Verified end-to-end TLS -> Nginx -> FastAPI -> PostgreSQL"
} | ConvertTo-Json
$created = Invoke-RestMethod -Uri "$BaseUrl/api/events" -Method Post -ContentType "application/json" -Body $body
$listed = Invoke-RestMethod -Uri "$BaseUrl/api/events?limit=5" -Method Get
if ($listed.count -lt 1) { throw "Expected at least 1 event in PostgreSQL" }
Write-Host "  PASS: Created event ID $($created.id); total returned: $($listed.count)"

Write-Host "[5/5] Checking private-only Prometheus & Grafana on localhost..."
$prom = Invoke-WebRequest -Uri "http://127.0.0.1:9090/-/healthy" -UseBasicParsing
$graf = Invoke-RestMethod -Uri "http://127.0.0.1:3000/api/health" -Method Get
if ($prom.StatusCode -ne 200 -or $graf.database -ne "ok") {
    throw "Monitoring health check failed"
}
Write-Host "  PASS: Prometheus healthy + Grafana database=$($graf.database)"
Write-Host "`nALL 5 SMOKE TESTS PASSED."
