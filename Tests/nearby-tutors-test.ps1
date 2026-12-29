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

function OurTutors($list, $names) {
  return ,@($list.teachers | Where-Object { $names -contains $_.user.name })
}

function CountNamed($tutors, $name) {
  return @($tutors | Where-Object { $_.user.name -eq $name }).Count
}

function MakeTutor($label, $id, $location, $adminToken) {
  $name = "$label Tutor $id"
  $signup = Call "POST" "/auth/signup" $null @{ name = $name; email = "$($label.ToLower())tutor$id@test.com"; password = "secret123"; role = "teacher" }
  $token = $signup.Body.token
  $profile = @{ subjects = @("Math"); availability = @("Sunday 6pm"); monthlyFee = 3000; area = "Test Area"; bio = "Nearby test" }
  if ($location) { $profile.lat = $location.lat; $profile.lng = $location.lng }
  $null = Call "PUT" "/teachers/me" $token $profile
  $mine = Call "GET" "/teachers/me" $token $null
  $profileId = $mine.Body.profile._id
  $null = Call "PATCH" "/admin/teachers/$profileId/verification" $adminToken @{ status = "approved" }
  return @{ Name = $name; Token = $token; ProfileId = $profileId }
}

$id = Get-Random

$admin = Call "POST" "/auth/login" $null @{ email = "admin@gharguru.com"; password = "Admin@12345" }
$adminToken = $admin.Body.token

$student = Call "POST" "/auth/signup" $null @{ name = "Nearby Student $id"; email = "nearbystudent$id@test.com"; password = "secret123"; role = "student" }
$studentToken = $student.Body.token

# Itahari (near the student), Biratnagar (about 23 km away), and one tutor with no location
$near = MakeTutor "Near" $id @{ lat = 26.6631; lng = 87.2796 } $adminToken
$far = MakeTutor "Far" $id @{ lat = 26.4525; lng = 87.2718 } $adminToken
$none = MakeTutor "NoLoc" $id $null $adminToken

$names = @($near.Name, $far.Name, $none.Name)
$studentSpot = "lat=26.6650&lng=87.2800"

# ---- nearest first ----
$r = Call "GET" "/teachers?$studentSpot" $studentToken $null
Check "student searches by location (200)" ($r.Status -eq 200)

$ours = OurTutors $r.Body $names
Check "nearest tutor comes first, then the farther one" ($ours.Count -eq 2 -and $ours[0].user.name -eq $near.Name -and $ours[1].user.name -eq $far.Name)
Check "near tutor is under 1 km away" ($ours.Count -ge 1 -and $ours[0].distanceKm -lt 1)
Check "far tutor is about 15 to 30 km away" ($ours.Count -eq 2 -and $ours[1].distanceKm -gt 15 -and $ours[1].distanceKm -lt 30)
Check "a tutor with no location is not in a location search" ((CountNamed $ours $none.Name) -eq 0)
Check "private data is not exposed (no email, documents or reject reason)" ($ours.Count -ge 1 -and ($ours[0].user.PSObject.Properties.Name -notcontains "email") -and ($ours[0].user.PSObject.Properties.Name -notcontains "password") -and ($ours[0].PSObject.Properties.Name -notcontains "documents") -and ($ours[0].PSObject.Properties.Name -notcontains "rejectReason"))

# ---- limits and filters ----
$r = Call "GET" "/teachers?$studentSpot&maxKm=5" $studentToken $null
$ours = OurTutors $r.Body $names
Check "maxKm=5 includes the near tutor" ($r.Status -eq 200 -and (CountNamed $ours $near.Name) -eq 1)
Check "maxKm=5 leaves out the far tutor" ($r.Status -eq 200 -and (CountNamed $ours $far.Name) -eq 0)

$r = Call "GET" "/teachers?$studentSpot&subject=Physics" $studentToken $null
Check "subject filter works together with location" ($r.Status -eq 200 -and (OurTutors $r.Body $names).Count -eq 0)

# ---- bad input ----
$r = Call "GET" "/teachers?lat=26.66" $studentToken $null
Check "lat without lng returns 400" ($r.Status -eq 400)

$r = Call "GET" "/teachers?lat=abc&lng=87.28" $studentToken $null
Check "lat=abc returns 400" ($r.Status -eq 400)

$r = Call "GET" "/teachers?lat=200&lng=87.28" $studentToken $null
Check "lat=200 returns 400" ($r.Status -eq 400)

$r = Call "GET" "/teachers?$studentSpot&maxKm=-1" $studentToken $null
Check "maxKm=-1 returns 400" ($r.Status -eq 400)

# ---- normal list still works ----
$r = Call "GET" "/teachers" $studentToken $null
Check "list without location still includes a tutor with no location" ($r.Status -eq 200 -and (OurTutors $r.Body $names).Count -eq 3)

# ---- tutor saving a location ----
$r = Call "PUT" "/teachers/me" $near.Token @{ lat = 100; lng = 87.28 }
Check "tutor cannot save lat=100 (400)" ($r.Status -eq 400)

$r = Call "PUT" "/teachers/me" $near.Token @{ lat = 26.66 }
Check "tutor cannot save lat without lng (400)" ($r.Status -eq 400)

$mine = Call "GET" "/teachers/me" $near.Token $null
Check "saved location is stored as [lng, lat]" ($mine.Body.profile.location.coordinates[0] -eq 87.2796 -and $mine.Body.profile.location.coordinates[1] -eq 26.6631)

# ---- clean up: hide these test tutors from real searches ----
foreach ($t in @($near, $far, $none)) {
  $null = Call "PATCH" "/admin/teachers/$($t.ProfileId)/verification" $adminToken @{ status = "rejected"; reason = "Test cleanup" }
}

Write-Host ""
Write-Host "Passed: $script:passed   Failed: $script:failed"