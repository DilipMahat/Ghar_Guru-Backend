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
$studentEmail = "usersstudent$id@test.com"
$teacherEmail = "usersteacher$id@test.com"

$student = Call "POST" "/auth/signup" $null @{ name = "Users Test Student"; email = $studentEmail; password = "secret123"; role = "student" }
$teacher = Call "POST" "/auth/signup" $null @{ name = "Users Test Teacher"; email = $teacherEmail; password = "secret123"; role = "teacher" }
$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }

$studentToken = $student.Body.token
$teacherToken = $teacher.Body.token
$adminToken = $admin.Body.token

# ---- list users ----
$r = Call "GET" "/admin/users" $null $null
Check "list users without token returns 401" ($r.Status -eq 401)

$r = Call "GET" "/admin/users" $studentToken $null
Check "student cannot list users (403)" ($r.Status -eq 403)

$r = Call "GET" "/admin/users" $teacherToken $null
Check "teacher cannot list users (403)" ($r.Status -eq 403)

$r = Call "GET" "/admin/users" $adminToken $null
Check "admin lists users (200)" ($r.Status -eq 200 -and $r.Body.count -ge 3)
$mine = @($r.Body.users | Where-Object { $_.email -eq $studentEmail })
Check "list contains the new student" ($mine.Count -eq 1)
Check "password is never returned" ($mine.Count -eq 1 -and ($mine[0].PSObject.Properties.Name -notcontains "password"))
$studentId = $mine[0]._id

$r = Call "GET" "/admin/users?role=teacher" $adminToken $null
$hasTeacher = @($r.Body.users | Where-Object { $_.email -eq $teacherEmail })
$hasStudent = @($r.Body.users | Where-Object { $_.email -eq $studentEmail })
Check "role=teacher contains the teacher but not the student" ($r.Status -eq 200 -and $hasTeacher.Count -eq 1 -and $hasStudent.Count -eq 0)

$r = Call "GET" "/admin/users?role=banana" $adminToken $null
Check "invalid role returns 400" ($r.Status -eq 400)

$r = Call "GET" "/admin/users?role=admin" $adminToken $null
$adminUser = @($r.Body.users | Where-Object { $_.email -eq "admin@gharguru.com" })
$adminId = $adminUser[0]._id

# ---- suspension ----
$path = "/admin/users/$studentId/suspension"

$r = Call "PATCH" $path $null @{ isSuspended = $true }
Check "suspend without token returns 401" ($r.Status -eq 401)

$r = Call "PATCH" $path $studentToken @{ isSuspended = $true }
Check "student cannot suspend (403)" ($r.Status -eq 403)

$r = Call "PATCH" $path $adminToken @{ isSuspended = "yes" }
Check "isSuspended must be true or false (400)" ($r.Status -eq 400)

$r = Call "PATCH" "/admin/users/not-an-id/suspension" $adminToken @{ isSuspended = $true }
Check "malformed id returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/admin/users/000000000000000000000000/suspension" $adminToken @{ isSuspended = $true }
Check "unknown id returns 404" ($r.Status -eq 404)

$r = Call "PATCH" "/admin/users/$adminId/suspension" $adminToken @{ isSuspended = $true }
Check "an admin account cannot be suspended (403)" ($r.Status -eq 403)

$r = Call "GET" "/auth/me" $studentToken $null
Check "student can use the API before suspension" ($r.Status -eq 200)

$r = Call "PATCH" $path $adminToken @{ isSuspended = $true }
Check "admin suspends the student (200)" ($r.Status -eq 200 -and $r.Body.user.isSuspended -eq $true)

$r = Call "GET" "/auth/me" $studentToken $null
Check "suspended student is blocked at once (403)" ($r.Status -eq 403)

$r = Call "PATCH" $path $adminToken @{ isSuspended = $false }
Check "admin reactivates the student (200)" ($r.Status -eq 200 -and $r.Body.user.isSuspended -eq $false)

$r = Call "GET" "/auth/me" $studentToken $null
Check "reactivated student can use the API again" ($r.Status -eq 200)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"