Using Module "../../../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    . (Join-Path $PSScriptRoot '../../../Helpers/ConsoleCapture.ps1')

    # Logging goes through [System.Console]::Out, which Pester does not capture; discard it so
    # expected warnings and errors from these tests don't clutter the test output.
    $script:capture = Start-ConsoleCapture
}

AfterAll {
    [void] (Stop-ConsoleCapture $script:capture)
}


Describe 'StepFactory' {
    BeforeAll {
        # Other test files reset the plugin registry singleton; make sure the plugin these tests rely on exists.
        [taskPluginRegistry]::GetInstance().RegisterPlugin([TextOutput])
    }

    BeforeEach {
        [Variables]::Reset()
    }

    It 'builds a StepItem for type step' {
        $item = [StepFactory]::Create(@{ type = 'step'; slug = 'step'; plugin = 'TextOutput'; parameters = @{ message = 'hi'; level = 'Trace' } })

        ($item -is [StepItem]) | Should -BeTrue
    }

    It 'builds a StepSection for type section' {
        $item = [StepFactory]::Create(@{ type = 'section'; slug = 'section' })

        ($item -is [StepSection]) | Should -BeTrue
    }

    It 'builds a StepSection when type is <Description>' -ForEach @(
        @{ Description = 'missing'; Config = @{ slug = 'section' } }
        @{ Description = 'empty'; Config = @{ type = ''; slug = 'section' } }
    ) {
        $item = [StepFactory]::Create($Config)

        ($item -is [StepSection]) | Should -BeTrue
    }

    It 'logs at Debug when type is missing' {
        [Variables]::GetInstance().Set('logTerminalLevel', 'Debug')
        $writer = Start-ConsoleCapture
        try {
            $null = [StepFactory]::Create(@{ slug = 'untyped' })
            $output = $writer.ToString()
        }
        finally {
            [void] (Stop-ConsoleCapture $writer)
        }

        $output | Should -Match "'untyped' has no type"
    }

    It 'rejects an unsupported type' {
        $exceptionType = [System.ArgumentException]

        { [StepFactory]::Create(@{ type = 'stpe'; slug = 'typo' }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'rejects a null config' {
        $exceptionType = [System.ArgumentNullException]

        { [StepFactory]::Create($null) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'does not register what it builds' {
        [Steps]::Reset()

        $null = [StepFactory]::Create(@{ type = 'section'; slug = 'unregistered' })

        [Steps]::GetInstance().Exists('unregistered') | Should -BeFalse
    }
}
