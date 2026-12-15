#Requires -Version 7.0
# Pester 4 and 5 compatible tests for scripts/container/Select-ImagePlatform.ps1 (master decision 0011).
# Run: Invoke-Pester -Script specs/323695-install-smb-csi-driver/assertions/Select-ImagePlatform.Tests.ps1

Describe 'Select-ImagePlatform' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $script:Selector = Join-Path $script:RepoRoot 'scripts\container\Select-ImagePlatform.ps1'

        function script:New-List {
            param([string[]] $Os)
            [pscustomobject]@{
                manifests = @($Os | ForEach-Object {
                        if ($_ -eq '') { [pscustomobject]@{ artifactType = 'application/vnd.cncf.notary.signature' } }
                        else { [pscustomobject]@{ platform = [pscustomobject]@{ os = $_; architecture = 'amd64' } } }
                    })
            }
        }
    }

    It 'exists' {
        Test-Path $script:Selector | Should -Be $true
    }

    Context 'windows/ manifest lists (decision 0011)' {
        It 'selects windows when Linux is listed first' {
            $r = & $script:Selector -Repository 'windows/k8s/sig-storage/csi-node-driver-registrar' -Tag 'v2.17.0' -Manifest (New-List 'linux', 'windows', 'windows')
            $r.Os | Should -Be 'windows'
            $r.Skip | Should -Be $false
        }

        It 'selects windows for a Windows-only list' {
            $r = & $script:Selector -Repository 'windows/sig-storage/smbplugin' -Tag 'v1.20.4-windows-hp' -Manifest (New-List 'windows')
            $r.Os | Should -Be 'windows'
            $r.Skip | Should -Be $false
        }

        It 'ignores unknown entries when choosing windows' {
            $r = & $script:Selector -Repository 'windows/foo' -Tag '1' -Manifest (New-List 'unknown', 'linux', 'unknown', 'windows')
            $r.Os | Should -Be 'windows'
        }

        It 'throws when the list has no windows entry' {
            $message = $null
            try { & $script:Selector -Repository 'windows/foo' -Tag '1' -Manifest (New-List 'linux', 'unknown') }
            catch { $message = $_.Exception.Message }
            $message | Should -BeLike '*no runnable windows entry*'
        }

        It 'still skips a referrer index with no runnable entries' {
            $r = & $script:Selector -Repository 'windows/foo' -Tag '1' -Manifest (New-List '')
            $r.Skip | Should -Be $true
            $r.Os | Should -Be ''
        }
    }

    Context "today's paths are unchanged" {
        It 'selects the first runnable entry of a list outside windows/' {
            $r = & $script:Selector -Repository 'k8s/sig-storage/csi-node-driver-registrar' -Tag 'v2.17.0' -Manifest (New-List 'linux', 'windows')
            $r.Os | Should -Be 'linux'
            $r.Skip | Should -Be $false
        }

        It 'selects windows outside windows/ when it is the first runnable entry' {
            $r = & $script:Selector -Repository 'foo' -Tag '1' -Manifest (New-List 'windows', 'linux')
            $r.Os | Should -Be 'windows'
        }

        It 'ignores unknown entries' {
            $r = & $script:Selector -Repository 'foo' -Tag '1' -Manifest (New-List 'unknown', 'linux')
            $r.Os | Should -Be 'linux'
        }

        It 'does not apply the windows rule to a repository that only contains windows/' {
            $r = & $script:Selector -Repository 'k8s/windows/foo' -Tag '1' -Manifest (New-List 'linux', 'windows')
            $r.Os | Should -Be 'linux'
        }

        It 'skips a list with no runnable entries' {
            $r = & $script:Selector -Repository 'foo' -Tag '1' -Manifest (New-List '', 'unknown')
            $r.Skip | Should -Be $true
            $r.Os | Should -Be ''
        }

        It 'skips a manifest with a subject' {
            $m = [pscustomobject]@{ subject = [pscustomobject]@{ digest = 'sha256:abc' }; config = [pscustomobject]@{ digest = 'sha256:def' } }
            $r = & $script:Selector -Repository 'foo' -Tag '1' -Manifest $m -ConfigOs 'linux'
            $r.Skip | Should -Be $true
        }

        It 'uses the config OS for a single-platform manifest' {
            $m = [pscustomobject]@{ config = [pscustomobject]@{ digest = 'sha256:def' } }
            $r = & $script:Selector -Repository 'windows/foo' -Tag '1' -Manifest $m -ConfigOs 'windows'
            $r.Os | Should -Be 'windows'
            $r.Skip | Should -Be $false
            $r = & $script:Selector -Repository 'foo' -Tag '1' -Manifest $m -ConfigOs 'linux'
            $r.Os | Should -Be 'linux'
        }

        It 'skips a referrer tag when no OS is found' {
            $r = & $script:Selector -Repository 'foo' -Tag ('sha256-' + ('a' * 64))
            $r.Skip | Should -Be $true
            $r.Os | Should -Be ''
        }

        It 'falls back to linux when the artifact cannot be classified' {
            $r = & $script:Selector -Repository 'foo' -Tag '1'
            $r.Os | Should -Be 'linux'
            $r.Skip | Should -Be $false
        }
    }
}
