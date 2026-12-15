$base = "http://localhost:5000/api/auth"
$stamp = Get-Date -Format "yyyyMMddHHmmss"
$email = "test$stamp@test.com"
$adminTry = "admintry$stamp@test.com"

function Post($path, $obj) {
  $json = $obj | ConvertTo-Json
  try {
    $r = Invoke-WebRequest -Method Post -Uri "$base$path" -ContentType "application/json" -Body $json -UseBasicParsing
    return @{ status = [int]$r.StatusCode; body = ($r.Content | ConvertFrom-Json) }
  } catch {
    $resp = $_.Exception.Response
    if ($null -eq $resp) { return @{ status = 0; body = $null } }
    $parsed = $null
    if ($_.ErrorDetails.Message) {
      try { $parsed = $_.ErrorDetails.Message | ConvertFrom-Json } catch { }
    }
    return @{ status = [int]$resp.StatusCode; body = $parsed }
  }
}

function Check($name, $actual, $expected) {
  if ($actual -eq $expected) {
    Write-Host "PASS  $name" -ForegroundColor Green
  } else {
    Write-Host "FAIL  $name (got $actual, expected $expected)" -ForegroundColor Red
  }
}

Write-Host "Gharguru auth tests (server must be running on port 5000)"
Write-Host ""

$r = Post "/signup" @{ name = "Test User"; email = $email; password = "pass1234"; phone = "9800000000"; address = "Itahari" }
Check "Signup with valid data returns 201" $r.status 201
Check "Signup response has no password" ($null -eq $r.body.user.password) $true

$r = Post "/signup" @{ name = "Test User"; email = $email; password = "pass1234" }
Check "Duplicate email returns 409" $r.status 409

$r = Post "/signup" @{ name = "Test User"; email = "short$stamp@test.com"; password = "123" }
Check "Short password returns 400" $r.status 400

$r = Post "/signup" @{ name = "Test User"; password = "pass1234" }
Check "Missing email returns 400" $r.status 400

$r = Post "/signup" @{ name = "Admin Try"; email = $adminTry; password = "pass1234"; role = "admin" }
Check "Signup with role admin becomes student" $r.body.user.role "student"

$r = Post "/login" @{ email = $email; password = "pass1234" }
Check "Login with correct password returns 200" $r.status 200
Check "Login returns a token" ([bool]$r.body.token) $true

$r = Post "/login" @{ email = $email; password = "wrongpass" }
Check "Wrong password returns 401" $r.status 401

$r = Post "/login" @{ email = "nobody$stamp@test.com"; password = "pass1234" }
Check "Unknown email returns 401" $r.status 401

$r = Post "/login" @{ email = $email }
Check "Login without password returns 400" $r.status 400

Write-Host ""
Write-Host "Done."