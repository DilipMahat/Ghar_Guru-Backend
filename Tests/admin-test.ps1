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
$studentEmail = "adminstudent$id@test.com"
$teacherEmail = "adminteacher$id@test.com"

$student = Call "POST" "/auth/signup" $null @{ name = "Admin Test Student"; email = $studentEmail; password = "secret123"; role = "student" }
$teacher = Call "POST" "/auth/signup" $null @{ name = "Admin Test Teacher"; email = $teacherEmail; password = "secret123"; role = "teacher" }
$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }

$studentToken = $student.Body.token
$teacherToken = $teacher.Body.token
$adminToken = $admin.Body.token

$null = Call "PUT" "/teachers/me" $teacherToken @{ subjects = @("Math"); availability = @("Sunday 6pm"); monthlyFee = 3000; area = "Itahari"; bio = "Admin test profile" }

# ---- list teachers ----
$r = Call "GET" "/admin/teachers" $null $null
Check "no token returns 401" ($r.Status -eq 401)

$r = Call "GET" "/admin/teachers" $studentToken $null
Check "student cannot list teachers (403)" ($r.Status -eq 403)

$r = Call "GET" "/admin/teachers" $teacherToken $null
Check "teacher cannot list teachers (403)" ($r.Status -eq 403)

$r = Call "GET" "/admin/teachers" $adminToken $null
Check "admin lists teachers (200)" ($r.Status -eq 200 -and $r.Body.count -ge 1)
$mine = @($r.Body.teachers | Where-Object { $_.user.email -eq $teacherEmail })
Check "list contains the new teacher with user details" ($mine.Count -eq 1)
$profileId = $mine[0]._id

$r = Call "GET" "/admin/teachers?status=pending" $adminToken $null
$mine = @($r.Body.teachers | Where-Object { $_.user.email -eq $teacherEmail })
Check "status=pending contains the new teacher" ($r.Status -eq 200 -and $mine.Count -eq 1)

$r = Call "GET" "/admin/teachers?status=approved" $adminToken $null
$mine = @($r.Body.teachers | Where-Object { $_.user.email -eq $teacherEmail })
Check "status=approved does not contain the new teacher" ($r.Status -eq 200 -and $mine.Count -eq 0)

$r = Call "GET" "/admin/teachers?status=banana" $adminToken $null
Check "invalid status returns 400" ($r.Status -eq 400)

# ---- verification ----
$path = "/admin/teachers/$profileId/verification"

$r = Call "PATCH" $path $null @{ status = "approved" }
Check "verify without token returns 401" ($r.Status -eq 401)

$r = Call "PATCH" $path $teacherToken @{ status = "approved" }
Check "teacher cannot approve themselves (403)" ($r.Status -eq 403)

$r = Call "PATCH" $path $adminToken @{ status = "banana" }
Check "invalid verification status returns 400" ($r.Status -eq 400)

$r = Call "PATCH" $path $adminToken @{ status = "rejected" }
Check "reject without a reason returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/admin/teachers/not-an-id/verification" $adminToken @{ status = "approved" }
Check "malformed id returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/admin/teachers/000000000000000000000000/verification" $adminToken @{ status = "approved" }
Check "unknown id returns 404" ($r.Status -eq 404)

$r = Call "PATCH" $path $adminToken @{ status = "rejected"; reason = "Certificate is not clear" }
Check "admin rejects with a reason (200)" ($r.Status -eq 200 -and $r.Body.teacher.verifyStatus -eq "rejected" -and $r.Body.teacher.rejectReason -eq "Certificate is not clear")

$r = Call "PATCH" $path $adminToken @{ status = "approved" }
Check "admin approves and the reason is cleared" ($r.Status -eq 200 -and $r.Body.teacher.verifyStatus -eq "approved" -and $r.Body.teacher.rejectReason -eq "")

$r = Call "GET" "/teachers/me" $teacherToken $null
Check "teacher sees the approved status on their own profile" ($r.Status -eq 200 -and $r.Body.profile.verifyStatus -eq "approved")

$r = Call "GET" "/admin/teachers?status=approved" $adminToken $null
$mine = @($r.Body.teachers | Where-Object { $_.user.email -eq $teacherEmail })
Check "status=approved now contains the teacher" ($r.Status -eq 200 -and $mine.Count -eq 1)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"