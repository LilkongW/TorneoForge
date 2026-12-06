$ErrorActionPreference = "Stop"

$KeytoolPath = "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"
if (-not (Test-Path $KeytoolPath)) {
    $KeytoolPath = "keytool"
}

$AndroidDir = Join-Path $PSScriptRoot "..\android"
$KeystorePath = Join-Path $AndroidDir "app\upload-keystore.jks"
$KeyPropsPath = Join-Path $AndroidDir "key.properties"

if (Test-Path $KeystorePath) {
    Write-Host "Ya existe un keystore en: $KeystorePath" -ForegroundColor Yellow
    exit 1
}

$Password = Read-Host -Prompt "Ingresa una contrasena segura para tu keystore (minimo 6 caracteres)"
if ($Password.Length -lt 6) {
    Write-Host "La contrasena debe tener al menos 6 caracteres." -ForegroundColor Red
    exit 1
}

& $KeytoolPath -genkey -v `
    -keystore $KeystorePath `
    -storetype JKS `
    -keyalg RSA `
    -keysize 2048 `
    -validity 10000 `
    -alias upload `
    -storepass $Password `
    -keypass $Password `
    -dname "CN=TorneoForge, O=TorneoForge, L=City, ST=State, C=ES"

@"
storePassword=$Password
keyPassword=$Password
keyAlias=upload
storeFile=../app/upload-keystore.jks
"@ | Set-Content -Path $KeyPropsPath -Encoding ASCII

Write-Host ""
Write-Host "Keystore y android/key.properties creados correctamente." -ForegroundColor Green
Write-Host "Ahora ejecuta: flutter build appbundle --release" -ForegroundColor Cyan
