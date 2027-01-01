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

function MakeTutor($label, $id, $adminToken) {
  $name = "$label Tutor $id"
  $signup = Call "POST" "/auth/signup" $null @{ name = $name; email = "$($label.ToLower())tutor$id@test.com"; password = "secret123"; role = "teacher" }
  $token = $signup.Body.token
  $null = Call "PUT" "/teachers/me" $token @{ subjects = @("Math", "Science"); availability = @("Sunday 6pm", "Monday 6pm", "Tuesday 6pm"); monthlyFee = 3000; area = "Itahari" }
  $mine = Call "GET" "/teachers/me" $token $null
  $profileId = $mine.Body.profile._id
  $null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "approved" }
  return @{ Name = $name; Token = $token; ProfileId = $profileId }
}

$id = Get-Random

$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$student1Name = "List Student One $id"
$student1 = Call "POST" "/auth/signup" $null @{ name = $student1Name; email = "bliststudent1$id@test.com"; password = "secret123"; role = "student" }
$student2 = Call "POST" "/auth/signup" $null @{ name = "List Student Two $id"; email = "bliststudent2$id@test.com"; password = "secret123"; role = "student" }
$student1Token = $student1.Body.token
$student2Token = $student2.Body.token

$tutorA = MakeTutor "Alpha" $id $adminToken
$tutorB = MakeTutor "Bravo" $id $adminToken

$idle = Call "POST" "/auth/signup" $null @{ name = "Idle Tutor $id"; email = "idletutor$id@test.com"; password = "secret123"; role = "teacher" }
$idleToken = $idle.Body.token

# student 1 books: A Math, A Science, B Math (in this order). student 2 books: A Math
$null = Call "POST" "/bookings" $student1Token @{ tutorId = $tutorA.ProfileId; subject = "Math"; slots = @("Sunday 6pm") }
$null = Call "POST" "/bookings" $student1Token @{ tutorId = $tutorA.ProfileId; subject = "Science"; slots = @("Monday 6pm") }
$null = Call "POST" "/bookings" $student1Token @{ tutorId = $tutorB.ProfileId; subject = "Math"; slots = @("Sunday 6pm") }
$null = Call "POST" "/bookings" $student2Token @{ tutorId = $tutorA.ProfileId; subject = "Math"; slots = @("Tuesday 6pm") }

# ---- access ----
$r = Call "GET" "/bookings/mine" $null $null
Check "no token returns 401" ($r.Status -eq 401)

$r = Call "GET" "/bookings/mine" $adminToken $null
Check "admin cannot use it (403)" ($r.Status -eq 403)

# ---- student view ----
$r = Call "GET" "/bookings/mine" $student1Token $null
Check "student 1 gets the list (200)" ($r.Status -eq 200)
Check "student 1 sees exactly their 3 bookings" ($r.Body.count -eq 3)
Check "newest booking comes first (Bravo, Math)" ($r.Body.count -eq 3 -and $r.Body.bookings[0].subject -eq "Math" -and $r.Body.bookings[0].teacher.name -eq $tutorB.Name)
Check "student sees the tutor's name" ($r.Body.count -ge 1 -and $r.Body.bookings[0].teacher.name -eq $tutorB.Name)
Check "student does not see the tutor's email" ($r.Body.count -ge 1 -and ($r.Body.bookings[0].teacher.PSObject.Properties.Name -notcontains "email"))

$r = Call "GET" "/bookings/mine" $student2Token $null
Check "student 2 sees only their own 1 booking" ($r.Status -eq 200 -and $r.Body.count -eq 1)

# ---- tutor view ----
$r = Call "GET" "/bookings/mine" $tutorA.Token $null
Check "tutor Alpha sees the 3 requests sent to them" ($r.Status -eq 200 -and $r.Body.count -eq 3)
Check "tutor sees the student's name" ($r.Body.count -ge 1 -and (@($r.Body.bookings | Where-Object { $_.student.name -eq $student1Name }).Count -eq 2))
Check "tutor does not see the student's email" ($r.Body.count -ge 1 -and ($r.Body.bookings[0].student.PSObject.Properties.Name -notcontains "email"))

$r = Call "GET" "/bookings/mine" $tutorB.Token $null
Check "tutor Bravo sees only their 1 request" ($r.Status -eq 200 -and $r.Body.count -eq 1)

$r = Call "GET" "/bookings/mine" $idleToken $null
Check "a tutor with no requests gets an empty list (200)" ($r.Status -eq 200 -and $r.Body.count -eq 0)

# ---- status filter ----
$r = Call "GET" "/bookings/mine?status=pending" $student1Token $null
Check "status=pending returns the 3 pending bookings" ($r.Status -eq 200 -and $r.Body.count -eq 3)

$r = Call "GET" "/bookings/mine?status=accepted" $student1Token $null
Check "status=accepted returns none yet" ($r.Status -eq 200 -and $r.Body.count -eq 0)

$r = Call "GET" "/bookings/mine?status=banana" $student1Token $null
Check "an invalid status returns 400" ($r.Status -eq 400)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"