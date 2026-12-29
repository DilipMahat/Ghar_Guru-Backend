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

function FindTeacher($list, $name) {
  return ,@($list.teachers | Where-Object { $_.user.name -eq $name })
}

$id = Get-Random
$teacherName = "Listed Teacher $id"

$student = Call "POST" "/auth/signup" $null @{ name = "List Student $id"; email = "liststudent$id@test.com"; password = "secret123"; role = "student" }
$teacher = Call "POST" "/auth/signup" $null @{ name = $teacherName; email = "listteacher$id@test.com"; password = "secret123"; role = "teacher" }
$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }

$studentToken = $student.Body.token
$teacherToken = $teacher.Body.token
$adminToken = $admin.Body.token

$null = Call "PUT" "/teachers/me" $teacherToken @{ subjects = @("Math", "Science"); availability = @("Sunday 6pm"); monthlyFee = 3000; area = "Itahari Chowk"; bio = "List test profile" }
$mine = Call "GET" "/teachers/me" $teacherToken $null
$profileId = $mine.Body.profile._id

# ---- access ----
$r = Call "GET" "/teachers" $null $null
Check "no token returns 401" ($r.Status -eq 401)

$r = Call "GET" "/teachers" $teacherToken $null
Check "teacher cannot use the student list (403)" ($r.Status -eq 403)

$r = Call "GET" "/teachers" $adminToken $null
Check "admin cannot use the student list (403)" ($r.Status -eq 403)

# ---- pending tutors are hidden ----
$r = Call "GET" "/teachers" $studentToken $null
Check "student gets the list (200)" ($r.Status -eq 200)
Check "a pending tutor is not listed" ((FindTeacher $r.Body $teacherName).Count -eq 0)

# ---- approved tutors are shown ----
$null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "approved" }

$r = Call "GET" "/teachers" $studentToken $null
$found = FindTeacher $r.Body $teacherName
Check "an approved tutor is listed" ($found.Count -eq 1)
Check "private data is not exposed (no email, documents or reject reason)" ($found.Count -eq 1 -and ($found[0].user.PSObject.Properties.Name -notcontains "email") -and ($found[0].PSObject.Properties.Name -notcontains "documents") -and ($found[0].PSObject.Properties.Name -notcontains "rejectReason"))

# ---- filters ----
$r = Call "GET" "/teachers?subject=math" $studentToken $null
Check "subject=math matches Math (any capitals)" ($r.Status -eq 200 -and (FindTeacher $r.Body $teacherName).Count -eq 1)

$r = Call "GET" "/teachers?subject=Physics" $studentToken $null
Check "subject=Physics does not match" ($r.Status -eq 200 -and (FindTeacher $r.Body $teacherName).Count -eq 0)

$r = Call "GET" "/teachers?area=itahari" $studentToken $null
Check "area=itahari matches Itahari Chowk" ($r.Status -eq 200 -and (FindTeacher $r.Body $teacherName).Count -eq 1)

$r = Call "GET" "/teachers?area=Kathmandu" $studentToken $null
Check "area=Kathmandu does not match" ($r.Status -eq 200 -and (FindTeacher $r.Body $teacherName).Count -eq 0)

$r = Call "GET" "/teachers?subject=%28%2B%2A" $studentToken $null
Check "a tricky search text does not crash the server" ($r.Status -eq 200)

# ---- rejected tutors are hidden ----
$null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "rejected"; reason = "Test rejection" }
$r = Call "GET" "/teachers" $studentToken $null
Check "a rejected tutor is not listed" ((FindTeacher $r.Body $teacherName).Count -eq 0)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"