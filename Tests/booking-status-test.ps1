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
  $signup = Call "POST" "/auth/signup" $null @{ name = "$label Tutor $id"; email = "$($label.ToLower())statustutor$id@test.com"; password = "secret123"; role = "teacher" }
  $token = $signup.Body.token
  $null = Call "PUT" "/teachers/me" $token @{ subjects = @("Math", "Science"); availability = @("Sunday 6pm", "Monday 6pm", "Tuesday 6pm"); monthlyFee = 3000; area = "Itahari" }
  $mine = Call "GET" "/teachers/me" $token $null
  $profileId = $mine.Body.profile._id
  $null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "approved" }
  return @{ Token = $token; ProfileId = $profileId }
}

function MakeStudent($label, $id) {
  $s = Call "POST" "/auth/signup" $null @{ name = "$label Student $id"; email = "$($label.ToLower())statusstudent$id@test.com"; password = "secret123"; role = "student" }
  return $s.Body.token
}

$id = Get-Random

$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$s1 = MakeStudent "One" $id
$s2 = MakeStudent "Two" $id
$s3 = MakeStudent "Three" $id

$tutorA = MakeTutor "Alpha" $id $adminToken
$tutorB = MakeTutor "Bravo" $id $adminToken

# b1: s1 -> A Math Sunday | b2: s2 -> A Math Sunday+Monday (clashes with b1 on Sunday)
# b3: s1 -> A Science Tuesday | b4: s3 -> B Math Sunday
$b1 = (Call "POST" "/bookings" $s1 @{ tutorId = $tutorA.ProfileId; subject = "Math"; slots = @("Sunday 6pm") }).Body.booking._id
$b2 = (Call "POST" "/bookings" $s2 @{ tutorId = $tutorA.ProfileId; subject = "Math"; slots = @("Sunday 6pm", "Monday 6pm") }).Body.booking._id
$b3 = (Call "POST" "/bookings" $s1 @{ tutorId = $tutorA.ProfileId; subject = "Science"; slots = @("Tuesday 6pm") }).Body.booking._id
$b4 = (Call "POST" "/bookings" $s3 @{ tutorId = $tutorB.ProfileId; subject = "Math"; slots = @("Sunday 6pm") }).Body.booking._id

# ---- access ----
$r = Call "PATCH" "/bookings/$b1/status" $null @{ status = "accepted" }
Check "no token returns 401" ($r.Status -eq 401)

$r = Call "PATCH" "/bookings/$b1/status" $adminToken @{ status = "accepted" }
Check "admin cannot change a booking (403)" ($r.Status -eq 403)

# ---- tutor accepts ----
$r = Call "PATCH" "/bookings/$b1/status" $tutorA.Token @{ status = "accepted" }
Check "tutor accepts a pending booking (200, status accepted)" ($r.Status -eq 200 -and $r.Body.booking.status -eq "accepted")

# ---- wrong values ----
$r = Call "PATCH" "/bookings/$b3/status" $s1 @{ status = "accepted" }
Check "student cannot set accepted (400)" ($r.Status -eq 400)

$r = Call "PATCH" "/bookings/$b3/status" $tutorA.Token @{ status = "cancelled" }
Check "tutor cannot set cancelled (400)" ($r.Status -eq 400)

$r = Call "PATCH" "/bookings/$b3/status" $tutorA.Token @{ status = "active" }
Check "tutor cannot set active (400)" ($r.Status -eq 400)

$r = Call "PATCH" "/bookings/$b3/status" $tutorA.Token @{ note = "hello" }
Check "missing status returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/bookings/abc/status" $tutorA.Token @{ status = "accepted" }
Check "bad booking id returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/bookings/000000000000000000000000/status" $tutorA.Token @{ status = "accepted" }
Check "unknown booking id returns 404" ($r.Status -eq 404)

# ---- other people's bookings ----
$r = Call "PATCH" "/bookings/$b3/status" $tutorB.Token @{ status = "accepted" }
Check "another tutor cannot change the booking (404)" ($r.Status -eq 404)

$r = Call "PATCH" "/bookings/$b3/status" $s3 @{ status = "cancelled" }
Check "another student cannot cancel the booking (404)" ($r.Status -eq 404)

# ---- slot clash ----
$r = Call "PATCH" "/bookings/$b2/status" $tutorA.Token @{ status = "accepted" }
Check "accepting a booking with a taken slot returns 409" ($r.Status -eq 409)

$r = Call "GET" "/bookings/mine?status=pending" $s2 $null
Check "the clashing booking is still pending" ($r.Status -eq 200 -and $r.Body.count -eq 1)

# ---- decline ----
$r = Call "PATCH" "/bookings/$b2/status" $tutorA.Token @{ status = "declined" }
Check "tutor declines a pending booking (200, status declined)" ($r.Status -eq 200 -and $r.Body.booking.status -eq "declined")

$r = Call "PATCH" "/bookings/$b2/status" $tutorA.Token @{ status = "accepted" }
Check "a declined booking cannot be accepted (409)" ($r.Status -eq 409)

$r = Call "PATCH" "/bookings/$b1/status" $tutorA.Token @{ status = "accepted" }
Check "an accepted booking cannot be accepted again (409)" ($r.Status -eq 409)

# ---- student cancels ----
$r = Call "PATCH" "/bookings/$b1/status" $s1 @{ status = "cancelled" }
Check "student cancels an accepted booking (200, status cancelled)" ($r.Status -eq 200 -and $r.Body.booking.status -eq "cancelled")

$b5 = (Call "POST" "/bookings" $s2 @{ tutorId = $tutorA.ProfileId; subject = "Math"; slots = @("Sunday 6pm") }).Body.booking._id
$r = Call "PATCH" "/bookings/$b5/status" $tutorA.Token @{ status = "accepted" }
Check "after the cancel, the freed slot can be accepted again (200)" ($r.Status -eq 200)

$r = Call "PATCH" "/bookings/$b1/status" $s1 @{ status = "cancelled" }
Check "a cancelled booking cannot be cancelled again (409)" ($r.Status -eq 409)

$r = Call "PATCH" "/bookings/$b3/status" $s1 @{ status = "cancelled" }
Check "student cancels a pending booking (200)" ($r.Status -eq 200 -and $r.Body.booking.status -eq "cancelled")

$null = Call "PATCH" "/bookings/$b4/status" $tutorB.Token @{ status = "declined" }
$r = Call "PATCH" "/bookings/$b4/status" $s3 @{ status = "cancelled" }
Check "a declined booking cannot be cancelled (409)" ($r.Status -eq 409)

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"