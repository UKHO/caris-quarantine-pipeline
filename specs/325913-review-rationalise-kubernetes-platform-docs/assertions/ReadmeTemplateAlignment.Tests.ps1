Describe 'Quarantine README alignment with pipeline templates' {
    It 'documents only the active global registry destinations' {
        $repoRoot = (git -C $PSScriptRoot rev-parse --show-toplevel)
        $readme = Get-Content -LiteralPath (Join-Path $repoRoot 'README.md') -Raw
        $commonVariables = Get-Content -LiteralPath (Join-Path $repoRoot 'templates/common-variables.yml') -Raw
        $readme | Should -Match 'globalpreacr\.azurecr\.io'
        $readme | Should -Match 'globalliveacr\.azurecr\.io'
        $readme | Should -Not -Match 'carispreacr'
        $readme | Should -Not -Match 'carisliveacr'
        $commonVariables | Should -Match 'globalpreacr\.azurecr\.io'
        $commonVariables | Should -Match 'globalliveacr\.azurecr\.io'
    }

    It 'describes the distinct container and Helm promotion behavior' {
        $repoRoot = (git -C $PSScriptRoot rev-parse --show-toplevel)
        $readme = Get-Content -LiteralPath (Join-Path $repoRoot 'README.md') -Raw
        $helmTemplate = Get-Content -LiteralPath (Join-Path $repoRoot 'templates/helm-scan-template.yml') -Raw
        $readme | Should -Match '-snyk-scanned'
        $readme | Should -Match 'original.*Global Live|Global Live.*original'
        $helmTemplate | Should -Match '\$chartVersion-snyk-scanned'
        $helmTemplate | Should -Match 'chartArchivePath'
    }

    It 'contains a usable security notice' {
        $repoRoot = (git -C $PSScriptRoot rev-parse --show-toplevel)
        $securityNotice = Get-Content -LiteralPath (Join-Path $repoRoot 'SECURITY.md') -Raw
        $securityNotice | Should -Not -Match 'confidentially'
        $securityNotice | Should -Match 'confidentiality'
    }
}
