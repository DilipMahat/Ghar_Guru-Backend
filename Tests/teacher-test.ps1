$base = "http://localhost:5000/api"
$stamp = Get-Date -Format "yyyyMMddHHmmss"
$script:pass = 0
$script:fail = 0

function Check($name, $ok) {
  if ($ok) { Write-Host "PASS  $name" -ForegroundColor Green; $script:pass++ }
  else { Write-Host "FAIL  $name" -ForegroundColor Red; $script:fail++ }
}

function Call($method, $path, $token, $body) {
  $h = @{}
  if ($token) { $h["Authorization"] = "Bearer $token" }
  try {
    if ($body) {
      $r = Invoke-WebRequest -UseBasicParsing -Method $method -Uri "$base$path" -Headers $h -ContentType "application/json" -Body $body
    } else {
      $r = Invoke-WebRequest -UseBasicParsing -Method $method -Uri "$base$path" -Headers $h
    }
    return @{ Status = [int]$r.StatusCode; Json = ($r.Content | ConvertFrom-Json) }
  } catch {
    $code = [int]$_.Exception.Response.StatusCode
    $j = $null
    if ($_.ErrorDetails.Message) { $j = $_.ErrorDetails.Message | ConvertFrom-Json }
    return @{ Status = $code; Json = $j }
  }
}

# accounts
$s = Call "POST" "/auth/signup" $null ('{"name":"Test Student","email":"s' + $stamp + '@test.com","password":"123456"}')
Check "student signup returns 201 and role student" ($s.Status -eq 201 -and $s.Json.user.role -eq "student")
$studentToken = $s.Json.token

$t = Call "POST" "/auth/signup" $null ('{"name":"Test Teacher","email":"t' + $stamp + '@test.com","password":"123456","role":"teacher"}')
Check "teacher signup returns 201 and role teacher" ($t.Status -eq 201 -and $t.Json.user.role -eq "teacher")
$teacherToken = $t.Json.token

# profile edit (PATCH /auth/me)
$r = Call "PATCH" "/auth/me" $studentToken '{"name":"Changed Name","phone":"9800000001","address":"Itahari","role":"admin"}'
Check "profile edit changes name" ($r.Status -eq 200 -and $r.Json.user.name -eq "Changed Name")
Check "profile edit ignores role admin" ($r.Json.user.role -eq "student")

$r = Call "PATCH" "/auth/me" $studentToken '{}'
Check "empty profile edit returns 400" ($r.Status -eq 400)

$r = Call "PATCH" "/auth/me" $null '{"name":"No Token"}'
Check "profile edit without token returns 401" ($r.Status -eq 401)

# teacher profile
$r = Call "GET" "/teachers/me" $teacherToken $null
Check "teacher without profile returns 404" ($r.Status -eq 404)

$body = '{"subjects":["Math","Science"],"monthlyFee":3000,"area":"Itahari","bio":"5 years teaching","availability":["Mon 5pm","Wed 5pm"],"verifyStatus":"approved"}'
$r = Call "PUT" "/teachers/me" $teacherToken $body
Check "teacher saves profile" ($r.Status -eq 200 -and $r.Json.profile.area -eq "Itahari")
Check "teacher cannot verify themselves" ($r.Json.profile.verifyStatus -eq "pending")

$r = Call "GET" "/teachers/me" $teacherToken $null
Check "teacher reads own profile" ($r.Status -eq 200 -and $r.Json.profile.subjects.Count -eq 2)

$r = Call "PUT" "/teachers/me" $teacherToken '{"monthlyFee":"abc"}'
Check "invalid fee returns 400" ($r.Status -eq 400)

$r = Call "GET" "/teachers/me" $studentToken $null
Check "student cannot use teacher route (403)" ($r.Status -eq 403)

Write-Host ""
Write-Host "Passed: $script:pass   Failed: $script:fail"