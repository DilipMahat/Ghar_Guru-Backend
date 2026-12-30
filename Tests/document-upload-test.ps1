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
    if ($filePath) {
      $bytes = [System.IO.File]::ReadAllBytes($filePath)
      $fileContent = [System.Net.Http.ByteArrayContent]::new($bytes)
      $fileContent.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse($mime)
      $content.Add($fileContent, $fieldName, [System.IO.Path]::GetFileName($filePath))
    }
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
$tmp = Join-Path $env:TEMP "gharguru-upload-test-$id"
New-Item -ItemType Directory -Path $tmp | Out-Null

# small fake files
$pdf = Join-Path $tmp "citizen.pdf"
[System.IO.File]::WriteAllText($pdf, "%PDF-1.4 test file")
$jpg = Join-Path $tmp "degree.jpg"
[System.IO.File]::WriteAllBytes($jpg, [byte[]](255, 216, 255, 224, 0, 16, 74, 70, 73, 70))
$png = Join-Path $tmp "photo.png"
[System.IO.File]::WriteAllBytes($png, [byte[]](137, 80, 78, 71, 13, 10, 26, 10))
$txt = Join-Path $tmp "notes.txt"
[System.IO.File]::WriteAllText($txt, "hello")
$big = Join-Path $tmp "big.pdf"
[System.IO.File]::WriteAllBytes($big, (New-Object byte[] (6 * 1024 * 1024)))

# accounts
$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$student = Call "POST" "/auth/signup" $null @{ name = "Doc Student $id"; email = "docstudent$id@test.com"; password = "secret123"; role = "student" }
$studentToken = $student.Body.token

$noProfile = Call "POST" "/auth/signup" $null @{ name = "Doc NoProfile $id"; email = "docnoprofile$id@test.com"; password = "secret123"; role = "teacher" }
$noProfileToken = $noProfile.Body.token

$teacher = Call "POST" "/auth/signup" $null @{ name = "Doc Teacher $id"; email = "docteacher$id@test.com"; password = "secret123"; role = "teacher" }
$teacherToken = $teacher.Body.token
$null = Call "PUT" "/teachers/me" $teacherToken @{ subjects = @("Math"); monthlyFee = 2000; area = "Itahari" }

$route = "/teachers/me/documents"

# ---- access ----
$r = Upload $route $null $pdf "application/pdf" "document" "Citizenship"
Check "no token returns 401" ($r.Status -eq 401)

$r = Upload $route $studentToken $pdf "application/pdf" "document" "Citizenship"
Check "student cannot upload (403)" ($r.Status -eq 403)

$r = Upload $route $adminToken $pdf "application/pdf" "document" "Citizenship"
Check "admin cannot upload (403)" ($r.Status -eq 403)

# ---- tutor without a profile ----
$diskBefore = @(Get-ChildItem $uploadDir -File).Count
$r = Upload $route $noProfileToken $pdf "application/pdf" "document" "Citizenship"
Check "upload without a profile returns 404" ($r.Status -eq 404)
Check "that rejected upload leaves no file on disk" (@(Get-ChildItem $uploadDir -File).Count -eq $diskBefore)

# ---- good uploads ----
$r = Upload $route $teacherToken $pdf "application/pdf" "document" "Citizenship"
Check "PDF upload returns 201" ($r.Status -eq 201)
Check "label is saved" ($r.Status -eq 201 -and $r.Body.documents[0].name -eq "Citizenship")

$storedName = ""
if ($r.Status -eq 201) { $storedName = $r.Body.documents[0].url }
Check "file is on disk with a random name ending .pdf (not citizen.pdf)" ($storedName -match "\.pdf$" -and $storedName -ne "citizen.pdf" -and (Test-Path (Join-Path $uploadDir $storedName)))

$r = Upload $route $teacherToken $jpg "image/jpeg" "document" "Degree"
Check "JPG upload returns 201" ($r.Status -eq 201)

$r = Upload $route $teacherToken $png "image/png" "document" $null
Check "PNG without a label is saved as Document" ($r.Status -eq 201 -and @($r.Body.documents)[-1].name -eq "Document")

# ---- bad uploads ----
$diskAfterGood = @(Get-ChildItem $uploadDir -File).Count

$r = Upload $route $teacherToken $txt "text/plain" "document" "Notes"
Check "text file is rejected (400)" ($r.Status -eq 400)

$r = Upload $route $teacherToken $big "application/pdf" "document" "Big"
Check "file over 5 MB is rejected (400)" ($r.Status -eq 400)

$r = Upload $route $teacherToken $null $null "document" "Nothing"
Check "request with no file is rejected (400)" ($r.Status -eq 400)

$r = Upload $route $teacherToken $pdf "application/pdf" "file" "Wrong field"
Check "wrong field name is rejected (400)" ($r.Status -eq 400)

Check "rejected uploads left no files on disk" (@(Get-ChildItem $uploadDir -File).Count -eq $diskAfterGood)

# ---- limit of 5 documents ----
$r1 = Upload $route $teacherToken $pdf "application/pdf" "document" "Extra 1"
$r2 = Upload $route $teacherToken $pdf "application/pdf" "document" "Extra 2"
Check "two more uploads succeed (reaching 5)" ($r1.Status -eq 201 -and $r2.Status -eq 201)

$diskAtFive = @(Get-ChildItem $uploadDir -File).Count
$r = Upload $route $teacherToken $pdf "application/pdf" "document" "Sixth"
Check "6th upload is rejected (400)" ($r.Status -eq 400)

$mine = Call "GET" "/teachers/me" $teacherToken $null
Check "profile has exactly 5 documents and no extra file on disk" (@($mine.Body.profile.documents).Count -eq 5 -and @(Get-ChildItem $uploadDir -File).Count -eq $diskAtFive)

# ---- clean up ----
foreach ($d in @($mine.Body.profile.documents)) {
  $f = Join-Path $uploadDir $d.url
  if (Test-Path $f) { Remove-Item $f }
}
Remove-Item $tmp -Recurse -Force

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"