Add-Type -AssemblyName System.Net.Http

$base = "http://localhost:5000/api"
$script:passed = 0
$script:failed = 0

function Call($method, $path, $token, $body) {
  $headers = @{}
  if ($token) { $headers["Authorization"] = "Bearer $token" }
  try {
    $params = @{ Method = $method; Uri = "$base$path"; Headers = $headers; UseBasicParsing = $true }
    if ($body) {
      $params.Body = ($body | ConvertTo-Json)
      $params.ContentType = "application/json"
    }
    $r = Invoke-WebRequest @params
    return @{ Status = [int]$r.StatusCode; Body = ($r.Content | ConvertFrom-Json) }
  } catch {
    $code = 0
    if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
    return @{ Status = $code; Body = $null }
  }
}

function Upload($path, $token, $filePath, $mime, $fieldName, $label) {
  $client = [System.Net.Http.HttpClient]::new()
  try {
    if ($token) {
      $client.DefaultRequestHeaders.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new("Bearer", $token)
    }
    $content = [System.Net.Http.MultipartFormDataContent]::new()
    if ($label) { $content.Add([System.Net.Http.StringContent]::new($label), "name") }
    $bytes = [System.IO.File]::ReadAllBytes($filePath)
    $fileContent = [System.Net.Http.ByteArrayContent]::new($bytes)
    $fileContent.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse($mime)
    $content.Add($fileContent, $fieldName, [System.IO.Path]::GetFileName($filePath))
    $resp = $client.PostAsync("$base$path", $content).Result
    $text = $resp.Content.ReadAsStringAsync().Result
    $body = $null
    try { $body = $text | ConvertFrom-Json } catch {}
    return @{ Status = [int]$resp.StatusCode; Body = $body }
  } catch {
    return @{ Status = 0; Body = $null }
  } finally {
    $client.Dispose()
  }
}

function Download($path, $token) {
  $client = [System.Net.Http.HttpClient]::new()
  try {
    if ($token) {
      $client.DefaultRequestHeaders.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new("Bearer", $token)
    }
    $resp = $client.GetAsync("$base$path").Result
    $bytes = $resp.Content.ReadAsByteArrayAsync().Result
    $type = ""
    if ($resp.Content.Headers.ContentType) { $type = $resp.Content.Headers.ContentType.MediaType }
    return @{ Status = [int]$resp.StatusCode; Bytes = $bytes; ContentType = $type; NoSniff = $resp.Headers.Contains("X-Content-Type-Options") }
  } catch {
    return @{ Status = 0; Bytes = @(); ContentType = ""; NoSniff = $false }
  } finally {
    $client.Dispose()
  }
}

function Check($name, $ok) {
  if ($ok) {
    Write-Host "PASS  $name" -ForegroundColor Green
    $script:passed++
  } else {
    Write-Host "FAIL  $name" -ForegroundColor Red
    $script:failed++
  }
}

$id = Get-Random
$uploadDir = Join-Path $PSScriptRoot "..\uploads\documents"
$tmp = Join-Path $env:TEMP "gharguru-admindoc-test-$id"
New-Item -ItemType Directory -Path $tmp | Out-Null

$fileText = "%PDF-1.4 admin download test $id"
$pdf = Join-Path $tmp "certificate.pdf"
[System.IO.File]::WriteAllText($pdf, $fileText)

# accounts
$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$student = Call "POST" "/auth/signup" $null @{ name = "AdminDoc Student $id"; email = "admindocstudent$id@test.com"; password = "secret123"; role = "student" }
$studentToken = $student.Body.token

$teacherName = "AdminDoc Teacher $id"
$teacher = Call "POST" "/auth/signup" $null @{ name = $teacherName; email = "admindocteacher$id@test.com"; password = "secret123"; role = "teacher" }
$teacherToken = $teacher.Body.token
$null = Call "PUT" "/teachers/me" $teacherToken @{ subjects = @("Math"); monthlyFee = 2000; area = "Itahari" }

$up = Upload "/teachers/me/documents" $teacherToken $pdf "application/pdf" "document" "Certificate"
$docId = $up.Body.documents[0]._id
$storedName = $up.Body.documents[0].url

$mine = Call "GET" "/teachers/me" $teacherToken $null
$profileId = $mine.Body.profile._id

$route = "/admin/teachers/$profileId/documents/$docId"

# ---- access ----
$r = Download $route $null
Check "no token returns 401" ($r.Status -eq 401)

$r = Download $route $studentToken
Check "student cannot download (403)" ($r.Status -eq 403)

$r = Download $route $teacherToken
Check "teacher cannot download, even their own (403)" ($r.Status -eq 403)

# ---- admin download ----
$r = Download $route $adminToken
Check "admin downloads the document (200)" ($r.Status -eq 200)
Check "downloaded content matches what was uploaded" ($r.Status -eq 200 -and [System.Text.Encoding]::ASCII.GetString($r.Bytes) -eq $fileText)
Check "content type is application/pdf" ($r.ContentType -eq "application/pdf")
Check "nosniff header is sent" ($r.NoSniff -eq $true)

# ---- admin list shows documents ----
$list = Call "GET" "/admin/teachers?status=pending" $adminToken $null
$entry = @($list.Body.teachers | Where-Object { $_.user.name -eq $teacherName })
Check "admin teacher list shows the document with its id and label" ($entry.Count -eq 1 -and @($entry[0].documents).Count -eq 1 -and $entry[0].documents[0]._id -eq $docId -and $entry[0].documents[0].name -eq "Certificate")

# ---- bad ids ----
$r = Download "/admin/teachers/abc/documents/$docId" $adminToken
Check "bad profile id returns 400" ($r.Status -eq 400)

$r = Download "/admin/teachers/$profileId/documents/abc" $adminToken
Check "bad document id returns 400" ($r.Status -eq 400)

$r = Download "/admin/teachers/$profileId/documents/000000000000000000000000" $adminToken
Check "unknown document id returns 404" ($r.Status -eq 404)

$r = Download "/admin/teachers/000000000000000000000000/documents/$docId" $adminToken
Check "unknown profile id returns 404" ($r.Status -eq 404)

# ---- file missing on disk ----
Remove-Item (Join-Path $uploadDir $storedName)
$r = Download $route $adminToken
Check "document missing on disk returns 404" ($r.Status -eq 404)

Remove-Item $tmp -Recurse -Force

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"