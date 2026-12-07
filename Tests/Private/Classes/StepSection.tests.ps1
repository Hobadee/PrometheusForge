Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    . (Join-Path $PSScriptRoot '../../Helpers/ConsoleCapture.ps1')

    # Logging goes through [System.Console]::Out, which Pester does not capture; discard it so
    # expected warnings and errors from these tests don't clutter the test output.
    $script:capture = Start-ConsoleCapture
}

AfterAll {
    [void] (Stop-ConsoleCapture $script:capture)
}


Describe 'StepSection' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'inherits from StepBase' {
        $expectedType = [StepBase]

        [StepSection]::new(@{ type = 'section'; slug = 'section' }) | Should -BeOfType $expectedType
    }

    It 'builds without a plugin' {
        { [StepSection]::new(@{ type = 'section'; name = 'Section'; slug = 'section' }) } | Should -Not -Throw
    }

    It 'rejects an invalid slug' {
        $exceptionType = [System.ArgumentException]

        { [StepSection]::new(@{ type = 'section'; slug = 'not valid' }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'returns $null from Process() so it is not counted as a step' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section' })

        $section.Process() | Should -BeNullOrEmpty
        $section.IsProcessed() | Should -BeFalse
    }

    It 'records success and counts on Complete()' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section' })

        $section.Complete(3, 0)

        $section.IsProcessed() | Should -BeTrue
        $result = $section.GetResult()
        $result.success | Should -BeTrue
        $result.total | Should -Be 3
        $result.succeeded | Should -Be 3
        $result.failed | Should -Be 0
    }

    It 'records failure on Complete() when any child failed' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section' })

        $section.Complete(2, 1)

        $result = $section.GetResult()
        $result.success | Should -BeFalse
        $result.total | Should -Be 3
        $result.failed | Should -Be 1
    }

    It 'records skipped children on Complete(), without counting them in the total' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section' })

        $section.Complete(1, 0, 2)

        $result = $section.GetResult()
        $result.Status | Should -Be ([StepStatus]::Succeeded)
        $result.total | Should -Be 1
        $result.skipped | Should -Be 2
    }

    It 'counts no skipped children when Complete() is given only succeeded and failed' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section' })

        $section.Complete(1, 0)

        $section.GetResult().skipped | Should -Be 0
    }

    It 'registers its result as a variable when config.result is set' {
        $section = [StepSection]::new(@{ type = 'section'; slug = 'section'; result = 'sectionResult' })

        $section.Complete(1, 0)

        [Variables]::GetInstance().Get('sectionResult').success | Should -BeTrue
    }
}
