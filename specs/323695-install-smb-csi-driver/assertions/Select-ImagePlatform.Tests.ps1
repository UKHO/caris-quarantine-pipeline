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

Describe 'detect-platform.yml and README (static checks)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        $script:StepPath = Join-Path $script:RepoRoot 'templates\steps\detect-platform.yml'
        $script:StepText = Get-Content -Raw $script:StepPath
        $script:Readme = Get-Content -Raw (Join-Path $script:RepoRoot 'README.md')
    }

    It 'calls Select-ImagePlatform.ps1 from the az path' {
        $script:StepText | Should -Match '(?s)az acr manifest show.*?& \$selector[^\r\n]*-Manifest \$azManifest'
    }

    It 'calls Select-ImagePlatform.ps1 from the REST path' {
        $script:StepText | Should -Match '(?s)Invoke-RestMethod -Uri "https://\$registry/v2/\$repository/manifests/\$tag".*?& \$selector[^\r\n]*-Manifest \$restManifest'
    }

    It 'resolves the script from the checked-out repository' {
        $script:StepText | Should -Match 'scripts/container/Select-ImagePlatform\.ps1'
    }

    It 'still sets the os and skip outputs' {
        $script:StepText | Should -Match ([regex]::Escape('##vso[task.setvariable variable=os;isOutput=true]'))
        $script:StepText | Should -Match ([regex]::Escape('##vso[task.setvariable variable=skip;isOutput=true]true'))
        $script:StepText | Should -Match ([regex]::Escape('##vso[task.setvariable variable=skip;isOutput=true]false'))
        $script:StepText | Should -Match '(?m)^\s+name: platform\s*$'
    }

    It 'has no inline first-entry platform selection left' {
        $script:StepText | Should -Not -Match 'platform\.os[^\r\n]*Select-Object -First 1'
    }

    It 'documents the windows/ rule in the README' {
        $script:Readme | Should -Match 'Select-ImagePlatform\.ps1'
        $script:Readme | Should -Match '(?s)`windows/`.*?Windows'
    }

    It 'parses as YAML' {
        $parsed = $null
        if (Get-Command ConvertFrom-Yaml -ErrorAction SilentlyContinue) {
            $parsed = $script:StepText | ConvertFrom-Yaml
        }
        elseif (Get-Command yq -ErrorAction SilentlyContinue) {
            $null = & yq eval '.' $script:StepPath
            $LASTEXITCODE | Should -Be 0
            $parsed = 'parsed by yq'
        }
        else {
            throw 'No YAML parser available (install powershell-yaml or yq).'
        }
        $parsed | Should -Not -BeNullOrEmpty
    }

    It 'has an inline script that parses as PowerShell' {
        $match = [regex]::Match($script:StepText, '(?s)inlineScript: \|\r?\n(.*)$')
        $match.Success | Should -Be $true
        # Substitute Azure Pipelines template expressions and macros as the agent would.
        $script = $match.Groups[1].Value -replace '\$\{\{[^}]*\}\}', 'x' -replace '\$\([A-Za-z.]+\)', 'x'
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($script, [ref]$null, [ref]$errors)
        ($errors | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }) -join '; ' | Should -Be ''
    }

    Context 'inline script with a stubbed az' {
        BeforeAll {
            function script:Invoke-DetectStep {
                param([string] $Repository, [string] $Json)
                $inline = [regex]::Match($script:StepText, '(?s)inlineScript: \|\r?\n(.*)$').Groups[1].Value
                $inline = $inline.Replace('${{ parameters.sourceHost }}', 'ukhoacr.azurecr.io').
                    Replace('${{ parameters.sourceRepository }}', $Repository).
                    Replace('${{ parameters.sourceTag }}', 'v1').
                    Replace('$(Build.SourcesDirectory)', $script:RepoRoot)
                $path = Join-Path $TestDrive 'detect.ps1'
                Set-Content -Path $path -Value $inline
                $global:StubAzJson = $Json
                $global:StubRestCalls = 0
                function global:az { $global:LASTEXITCODE = 0; $global:StubAzJson }
                # Keep the REST fallback off the network: fail deterministically, as an unreachable registry would.
                function global:Invoke-RestMethod { $global:StubRestCalls++; throw 'stubbed REST call' }
                try { (& $path 6>&1 | Out-String) }
                finally { Remove-Item function:\az, function:\Invoke-RestMethod -ErrorAction SilentlyContinue }
            }
            $script:LinuxFirst = '{"manifests":[{"platform":{"os":"linux","architecture":"amd64"}},{"platform":{"os":"windows","architecture":"amd64"}}]}'
        }

        It 'sets os=windows for a windows/ list with Linux first' {
            $out = Invoke-DetectStep -Repository 'windows/k8s/sig-storage/csi-node-driver-registrar' -Json $script:LinuxFirst
            $out | Should -Match ([regex]::Escape('##vso[task.setvariable variable=os;isOutput=true]windows'))
            $out | Should -Match ([regex]::Escape('##vso[task.setvariable variable=skip;isOutput=true]false'))
        }

        It 'keeps os=linux for the same list outside windows/' {
            $out = Invoke-DetectStep -Repository 'k8s/sig-storage/csi-node-driver-registrar' -Json $script:LinuxFirst
            $out | Should -Match ([regex]::Escape('##vso[task.setvariable variable=os;isOutput=true]linux'))
        }

        It 'sets skip=true for a signature index' {
            $out = Invoke-DetectStep -Repository 'foo' -Json '{"manifests":[{"artifactType":"application/vnd.cncf.notary.signature"}]}'
            $out | Should -Match ([regex]::Escape('##vso[task.setvariable variable=skip;isOutput=true]true'))
            # The REST fallback ran against the stub, not the live registry.
            $out | Should -Match 'REST API fallback failed: stubbed REST call'
            $global:StubRestCalls | Should -BeGreaterThan 0
        }

        It 'fails for a windows/ list with no windows entry' {
            { Invoke-DetectStep -Repository 'windows/foo' -Json '{"manifests":[{"platform":{"os":"linux","architecture":"amd64"}}]}' } | Should -Throw
        }
    }
}
