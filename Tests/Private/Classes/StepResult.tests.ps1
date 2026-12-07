Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

Describe 'StepResult' {
    Context 'construction' {
        It 'starts Pending and unprocessed, with no success or skip reason' {
            $result = [StepResult]::new()

            $result.Status | Should -Be ([StepStatus]::Pending)
            $result.IsProcessed() | Should -BeFalse
            $result.Success | Should -BeNullOrEmpty
            $result.SkipReason | Should -BeNullOrEmpty
        }
    }

    Context 'RecordSkip' {
        It 'records the skip and its reason, with an empty success' {
            $result = [StepResult]::new()

            $result.RecordSkip('because')

            $result.Status | Should -Be ([StepStatus]::Skipped)
            $result.IsProcessed() | Should -BeTrue
            $result.SkipReason | Should -Be 'because'
            $result.Success | Should -BeNullOrEmpty
        }

        It 'is shared by every kind of result: <Type>' -ForEach @(
            @{ Type = 'StepItemResult'; New = { [StepItemResult]::new() } }
            @{ Type = 'StepSectionResult'; New = { [StepSectionResult]::new() } }
        ) {
            $result = & $New
            $baseType = [StepResult]

            $result | Should -BeOfType $baseType
            $result.RecordSkip('because')

            $result.Status | Should -Be ([StepStatus]::Skipped)
            $result.SkipReason | Should -Be 'because'
        }
    }
}
