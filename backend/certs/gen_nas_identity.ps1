param(
    [string[]]$ServerUrls = @("https://172.18.148.214:8443", "https://192.168.1.17:8443", "https://154.12.31.232:8443", "https://nas.dgsysu.cn:8443"),
    [String]$Password = "123456",
    [string]$Username = "admin"
)

$ErrorActionPreference = "Stop"

if ($Username -eq "<INHERIT>") {
    Write-Error "Username cannot be reserved keyword '<INHERIT>'."
    exit 1
}

# 1. OpenSSL Checks
if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
    Write-Error "OpenSSL not found in PATH."
    exit 1
}

# 2. CA Generation (Idempotent)
if ((Test-Path "ca_cert.pem") -and (Test-Path "ca_key.pem")) {
    Write-Host "Found existing CA. Skipping CA generation."
} else {
    Write-Host "Generating CA..."
    openssl req -x509 -newkey rsa:4096 -days 3650 -nodes -keyout ca_key.pem -out ca_cert.pem -subj "/CN=MyNAS_CA"
}

# Helper: Extract Host from URL
function Get-HostFromUrl {
    param([string]$Url)
    if ($Url -match "https?://([^:/]+)") {
        return $Matches[1]
    }
    return $null
}

# 3. Server Cert Generation (Idempotent)
if ((Test-Path "server_cert.pem") -and (Test-Path "server_key.pem")) {
    Write-Host "Found existing Server Cert. Skipping Server Cert generation."
    Write-Warning "To update IPs/Domains, please delete server_cert.pem and server_key.pem manually."
} else {
    Write-Host "Generating Server Cert..."

    # Parse URLs for SANs
    $AutoDns = @("localhost", "dgsysu.cn", "nas.dgsysu.cn", "www.dgsysu.cn")
    $AutoIps = @("127.0.0.1")

    foreach ($Url in $ServerUrls) {
        $HostStr = Get-HostFromUrl $Url
        if ($HostStr) {
            if ($HostStr -match "^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$") {
                $AutoIps += $HostStr
            } else {
                $AutoDns += $HostStr
            }
        }
    }

    $AutoDns = $AutoDns | Select-Object -Unique
    $AutoIps = $AutoIps | Select-Object -Unique

    # Build SAN Config
    $sanBuilder = @()
    $sanBuilder += "[ server_ext ]"
    $sanBuilder += "authorityKeyIdentifier=keyid,issuer"
    $sanBuilder += "basicConstraints=CA:FALSE"
    $sanBuilder += "keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment"
    $sanBuilder += "subjectAltName = @alt_names"
    $sanBuilder += ""
    $sanBuilder += "[ alt_names ]"

    $dnsIdx = 1
    foreach ($d in $AutoDns) {
        $sanBuilder += "DNS.$dnsIdx = $d"
        $dnsIdx++
    }

    $ipIdx = 1
    foreach ($i in $AutoIps) {
        $sanBuilder += "IP.$ipIdx = $i"
        $ipIdx++
    }
    
    $sanConfig = $sanBuilder -join "`n"
    Write-Host "SAN Config:`n$sanConfig"
    Set-Content server_ext.cnf $sanConfig -Encoding Ascii

    openssl req -new -newkey rsa:4096 -nodes -keyout server_key.pem -out server.csr -subj "/CN=localhost"
    openssl x509 -req -in server.csr -CA ca_cert.pem -CAkey ca_key.pem -CAcreateserial -out server_cert.pem -days 3650 -sha256 -extfile server_ext.cnf -extensions server_ext
}

# 4. Generate Client Cert (Unique per user)
$ClientKey = "client_key_${Username}.pem"
$ClientCsr = "client_csr_${Username}.pem"
$ClientCert = "client_cert_${Username}.pem"
$ClientPkcs8 = "client_key_pkcs8_${Username}.pem"
$OutputConfig = "user_identity_${Username}.nas-config"

Write-Host "Generating Client Identity ($Username)..."
openssl req -new -newkey rsa:4096 -nodes -keyout $ClientKey -out $ClientCsr -subj "/CN=$Username"
openssl x509 -req -in $ClientCsr -CA ca_cert.pem -CAkey ca_key.pem -CAcreateserial -out $ClientCert -days 3650 -sha256

# Convert Client Key to PKCS8 (for Dart/Rust)
openssl pkcs8 -topk8 -inform PEM -outform PEM -in $ClientKey -out $ClientPkcs8 -nocrypt

# 5. Create .nas-config
Write-Host "Encrypting Identity into $OutputConfig..."

$CaContent = Get-Content ca_cert.pem -Raw
$ClientCertContent = Get-Content $ClientCert -Raw
$ClientKeyContent = Get-Content $ClientPkcs8 -Raw

$PayloadObj = @{
    serverUrl = $ServerUrls[0]
    serverUrls = $ServerUrls
    ca = $CaContent
    clientCert = $ClientCertContent
    privateKey = $ClientKeyContent
}
$Payload = $PayloadObj | ConvertTo-Json -Compress

# Encryption (AES-256-CBC + PBKDF2)
# Using .NET classes available in PowerShell
$Rfc2898 = New-Object System.Security.Cryptography.Rfc2898DeriveBytes $Password, 32, 10000
$Key = $Rfc2898.GetBytes(32)
$Salt = $Rfc2898.Salt

$Aes = [System.Security.Cryptography.Aes]::Create()
$Aes.Key = $Key
$Aes.Mode = [System.Security.Cryptography.CipherMode]::CBC
$Aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
$Aes.GenerateIV()
$IV = $Aes.IV

$Encryptor = $Aes.CreateEncryptor()
$PayloadBytes = [System.Text.Encoding]::UTF8.GetBytes($Payload)
$EncryptedBytes = $Encryptor.TransformFinalBlock($PayloadBytes, 0, $PayloadBytes.Length)

$OutputJson = @{
    salt = [Convert]::ToBase64String($Salt)
    iv = [Convert]::ToBase64String($IV)
    ciphertext = [Convert]::ToBase64String($EncryptedBytes)
} | ConvertTo-Json

Set-Content $OutputConfig $OutputJson -Encoding Ascii
Write-Host "Done! $OutputConfig generated."
Write-Host "Default Password: $Password"
