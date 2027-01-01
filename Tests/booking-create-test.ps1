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

$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$student1 = Call "POST" "/auth/signup" $null @{ name = "Book Student One $id"; email = "bookstudent1$id@test.com"; password = "secret123"; role = "student" }
$student2 = Call "POST" "/auth/signup" $null @{ name = "Book Student Two $id"; email = "bookstudent2$id@test.com"; password = "secret123"; role = "student" }
$student1Token = $student1.Body.token
$student2Token = $student2.Body.token

# an approved tutor with 7 weekly slots
$teacher = Call "POST" "/auth/signup" $null @{ name = "Book Tutor $id"; email = "booktutor$id@test.com"; password = "secret123"; role = "teacher" }
$teacherToken = $teacher.Body.token
$null = Call "PUT" "/teachers/me" $teacherToken @{
  subjects = @("Math", "Science")
  availability = @("Sunday 6pm", "Monday 6pm", "Tuesday 6pm", "Wednesday 6pm", "Thursday 6pm", "Friday 6pm", "Saturday 6pm")
  monthlyFee = 3500
  area = "Itahari"
}
$mine = Call "GET" "/teachers/me" $teacherToken $null
$profileId = $mine.Body.profile._id
$teacherUserId = $mine.Body.profile.user
$null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "approved" }

# a tutor who is still pending (not approved)
$pending = Call "POST" "/auth/signup" $null @{ name = "Book Pending $id"; email = "bookpending$id@test.com"; password = "secret123"; role = "teacher" }
$null = Call "PUT" "/teachers/me" $pending.Body.token @{ subjects = @("Math"); availability = @("Sunday 6pm"); monthlyFee = 2000 }
$pendingMine = Call "GET" "/teachers/me" $pending.Body.token $null
$pendingProfileId = $pendingMine.Body.profile._id

# ---- access ----
$good = @{ tutorId = $profileId; subject = "math"; slots = @("sunday 6PM", "Monday 6pm"); message = "Hello"; monthlyFee = 1; status = "active" }

$r = Call "POST" "/bookings" $null $good
Check "no token returns 401" ($r.Status -eq 401)

$r = Call "POST" "/bookings" $teacherToken $good
Check "teacher cannot book (403)" ($r.Status -eq 403)

$r = Call "POST" "/bookings" $adminToken $good
Check "admin cannot book (403)" ($r.Status -eq 403)

# ---- a good booking ----
$r = Call "POST" "/bookings" $student1Token $good
Check "student creates a booking (201)" ($r.Status -eq 201)
Check "status is pending even though the request said active" ($r.Status -eq 201 -and $r.Body.booking.status -eq "pending")
Check "fee is copied from the tutor (3500), not from the request (1)" ($r.Status -eq 201 -and $r.Body.booking.monthlyFee -eq 3500)
Check "subject and slots are saved in the tutor's own spelling" ($r.Status -eq 201 -and $r.Body.booking.subject -eq "Math" -and (@($r.Body.booking.slots) -join ",") -eq "Sunday 6pm,Monday 6pm")
Check "booking is linked to the tutor's user" ($r.Status -eq 201 -and $r.Body.booking.teacher -eq $teacherUserId)

# ---- duplicates ----
$r = Call "POST" "/bookings" $student1Token $good
Check "same student, tutor and subject again returns 409" ($r.Status -eq 409)

$r = Call "POST" "/bookings" $student1Token @{ tutorId = $profileId; subject = "Science"; slots = @("Tuesday 6pm") }
Check "same tutor, different subject is allowed (201)" ($r.Status -eq 201)

$r = Call "POST" "/bookings" $student2Token $good
Check "a different student can book the same tutor and subject (201)" ($r.Status -eq 201)

# ---- slot rules ----
$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Science"; slots = @("Sunday 6pm", "Monday 6pm", "Tuesday 6pm", "Wednesday 6pm", "Thursday 6pm", "Friday 6pm", "Saturday 6pm") }
Check "7 slots returns 400 (maximum is 6)" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Science"; slots = @() }
Check "0 slots returns 400" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Science"; slots = @("Sunday 6pm", "sunday 6PM") }
Check "the same slot twice returns 400" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Science"; slots = @("Sunday 3am") }
Check "a slot the tutor does not offer returns 400" ($r.Status -eq 400)

# ---- subject and tutor rules ----
$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Physics"; slots = @("Sunday 6pm") }
Check "a subject the tutor does not teach returns 400" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; slots = @("Sunday 6pm") }
Check "missing subject returns 400" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = "abc"; subject = "Math"; slots = @("Sunday 6pm") }
Check "bad tutorId returns 400" ($r.Status -eq 400)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = "000000000000000000000000"; subject = "Math"; slots = @("Sunday 6pm") }
Check "unknown tutorId returns 404" ($r.Status -eq 404)

$r = Call "POST" "/bookings" $student2Token @{ tutorId = $pendingProfileId; subject = "Math"; slots = @("Sunday 6pm") }
Check "a tutor who is not approved returns 404" ($r.Status -eq 404)

# ---- message rule ----
$r = Call "POST" "/bookings" $student2Token @{ tutorId = $profileId; subject = "Science"; slots = @("Sunday 6pm"); message = ("x" * 301) }
Check "a message over 300 characters returns 400" ($r.Status -eq 400)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"