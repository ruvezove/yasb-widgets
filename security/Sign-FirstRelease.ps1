[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Output,
 [switch]$Fixture
)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -lt 7 -or !$IsWindows){throw 'Run with PowerShell 7 on Windows.'}
function Assert-Local([string]$Path){
 for($probe=$Path;$probe;$probe=Split-Path -Parent $probe){
  if(Test-Path -LiteralPath $probe){
   if((Get-Item -Force -LiteralPath $probe).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked path refused.'}
  }
 }
}
$manifest=Join-Path $PSScriptRoot 'yasb-update.json'
$payload=Join-Path $PSScriptRoot 'yasb-update.zip'
Assert-Local $manifest; Assert-Local $payload
$wantManifest='9F58286F1E529E1C35602A5AF929C343CF2B10399B188FB3FABD67BF4A342143'
$wantZip='457FAD0F0357F8C784D2A21C94BA673B3FEB3487AC7665DE3CDEED7FE19159A3'
# Read then hash the very bytes to sign rather than reopening a checked file.
$m=[IO.File]::ReadAllBytes($manifest)
$z=[IO.File]::ReadAllBytes($payload)
if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($m)) -cne $wantManifest -or
   [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($z)) -cne $wantZip){
 throw 'Input differs from the reviewed sequence-1 bootstrap baseline.'
}
$out=[IO.Path]::GetFullPath($Output)
Assert-Local $out
if(Test-Path -LiteralPath $out){throw 'Output must be a new directory.'}
if(![IO.Directory]::Exists((Split-Path -Parent $out))){throw 'Output parent does not exist.'}
$keyRoot=Join-Path $env:LOCALAPPDATA 'RuveYasbSigning'
$name='Ruve.YASBWidgets.ReleaseSigning.v1.20261219'
if($Fixture){$name='Ruve.YASBWidgets.OfflineTest.'+[guid]::NewGuid().ToString('N')}
$provider=[Security.Cryptography.CngProvider]::MicrosoftSoftwareKeyStorageProvider
$userOnly=[Security.Cryptography.CngKeyOpenOptions]::None
$created=$false
$key=$null
$rsa=$null
try {
 if([Security.Cryptography.CngKey]::Exists($name,$provider,$userOnly)){
  if($Fixture){throw 'Unexpected disposable key collision.'}
  $key=[Security.Cryptography.CngKey]::Open($name,$provider,$userOnly)
 } else {
  $creation=[Security.Cryptography.CngKeyCreationParameters]::new()
  $creation.Provider=$provider
  $creation.ExportPolicy=[Security.Cryptography.CngExportPolicies]::None
  $creation.KeyUsage=[Security.Cryptography.CngKeyUsages]::Signing
  $creation.KeyCreationOptions=[Security.Cryptography.CngKeyCreationOptions]::None
  [void]$creation.Parameters.Add([Security.Cryptography.CngProperty]::new('Length',[BitConverter]::GetBytes([int]3072),[Security.Cryptography.CngPropertyOptions]::None))
  $key=[Security.Cryptography.CngKey]::Create([Security.Cryptography.CngAlgorithm]::Rsa,$name,$creation)
  $created=$true
 }
 if($key.IsMachineKey -or $key.IsEphemeral -or $key.ExportPolicy -ne [Security.Cryptography.CngExportPolicies]::None -or
    $key.KeyUsage -ne [Security.Cryptography.CngKeyUsages]::Signing -or $key.KeySize -ne 3072 -or
    $key.Algorithm -ne [Security.Cryptography.CngAlgorithm]::Rsa -or $key.Provider -ne $provider){
   throw 'Windows did not confirm a non-exportable current-user RSA-3072 signing key.'
 }
 $rsa=[Security.Cryptography.RSACng]::new($key)
 $pub=$rsa.ExportParameters($false)
 $modulus=[Convert]::ToHexString($pub.Modulus).ToLowerInvariant()
 if($modulus.Length -ne 768 -or [Convert]::ToHexString($pub.Exponent) -cne '010001'){throw 'Unsupported public RSA format.'}
 $public=[Text.Encoding]::UTF8.GetBytes(('{"n":"'+$modulus+'","e":65537}'))
 $keyHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($public)).ToLowerInvariant()
 if(!$Fixture){
   Assert-Local $keyRoot
   [void][IO.Directory]::CreateDirectory($keyRoot)
   $marker=Join-Path $keyRoot 'public-key.json'
   Assert-Local $marker
   if(Test-Path -LiteralPath $marker){
     if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($marker))).ToLowerInvariant() -cne $keyHash){throw 'Public key pin differs from the persisted key; stop.'}
   } elseif(!$created) {
     throw 'Existing named key lacks verified public marker; do not silently adopt it.'
   } else {
     $s=[IO.File]::Open($marker,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
     try{$s.Write($public)}finally{$s.Dispose()}
   }
 }
 $sha=[Security.Cryptography.HashAlgorithmName]::SHA256
 $pad=[Security.Cryptography.RSASignaturePadding]::Pkcs1
 $sig=$rsa.SignData($m,$sha,$pad)
 if($sig.Length -ne 384 -or !$rsa.VerifyData($m,$sig,$sha,$pad)){throw 'Signature verification failed.'}
 [void][IO.Directory]::CreateDirectory($out)
 foreach($item in @(@('public-key.json',$public),@('yasb-update.json',$m),@('yasb-update.sig',$sig),@('yasb-update.zip',$z))){
  $file=Join-Path $out $item[0]
  $s=[IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
  try{$s.Write([byte[]]$item[1])}finally{$s.Dispose()}
 }
 "Public key SHA-256: $keyHash"
 "Signature checked: RSA-3072 PKCS#1 SHA-256; key export disabled; scope current Windows user."
} finally {
 if($rsa){$rsa.Dispose()}
 if($key){
  if($Fixture -and $created -and $name.StartsWith('Ruve.YASBWidgets.OfflineTest.')){$key.Delete()}
  $key.Dispose()
 }
}
