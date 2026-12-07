Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

Describe 'StepSectionResult' {
    Context 'construction' {
        It 'starts Pending, with no counts' {
            $result = [StepSectionResult]::new()

            $result.Status | Should -Be ([StepStatus]::Pending)
            $result.IsProcessed() | Should -BeFalse
            $result.Total | Should -BeNullOrEmpty
            $result.Skipped | Should -BeNullOrEmpty
        }

        It 'has no attempts or plugin output' {
            $result = [StepSectionResult]::new()

            $result.PSObject.Properties['Attempts'] | Should -BeNullOrEmpty
            $result.PSObject.Properties['Object'] | Should -BeNullOrEmpty
        }
    }

    Context 'RecordSection' {
        It 'records child counts, leaving skipped children out of the total' {
            $result = [StepSectionResult]::new()

            $result.RecordSection(2, 0, 3)

            $result.Status | Should -Be ([StepStatus]::Succeeded)
            $result.IsProcessed() | Should -BeTrue
            $result.Success | Should -BeTrue
            $result.Total | Should -Be 2
            $result.Succeeded | Should -Be 2
            $result.Failed | Should -Be 0
            $result.Skipped | Should -Be 3
        }

        It 'records a failure when any child failed' {
            $result = [StepSectionResult]::new()

            $result.RecordSection(1, 1, 0)

            $result.Status | Should -Be ([StepStatus]::Failed)
            $result.Success | Should -BeFalse
            $result.Total | Should -Be 2
        }
    }
}
