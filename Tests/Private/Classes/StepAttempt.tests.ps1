Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

Describe 'StepAttempt' {
    It 'starts unfinished, with every field empty' {
        $attempt = [StepAttempt]::new()

        $attempt.IsFinished() | Should -BeFalse
        $attempt.Number | Should -Be 0
        $attempt.Success | Should -BeNullOrEmpty
        $attempt.Object | Should -BeNullOrEmpty
        $attempt.Error | Should -BeNullOrEmpty
        $attempt.StartTime | Should -BeNullOrEmpty
        $attempt.ExecutionTime | Should -BeNullOrEmpty
    }

    It 'records a success with its output and timing' {
        $attempt = [StepAttempt]::new()

        $attempt.Start()
        $attempt.Succeed(@{ value = 42 })

        $attempt.IsFinished() | Should -BeTrue
        $attempt.Success | Should -BeTrue
        $attempt.Object.value | Should -Be 42
        $attempt.Error | Should -BeNullOrEmpty
        $attempt.StartTime | Should -BeOfType ([datetime])
        $attempt.EndTime | Should -BeGreaterOrEqual $attempt.StartTime
        $attempt.ExecutionTime | Should -BeGreaterOrEqual 0
    }

    It 'records a failure with its error and timing' {
        $attempt = [StepAttempt]::new()

        $attempt.Start()
        $attempt.Fail('nope')

        $attempt.IsFinished() | Should -BeTrue
        $attempt.Success | Should -BeFalse
        $attempt.Error | Should -Be 'nope'
        $attempt.Object | Should -BeNullOrEmpty
        $attempt.ExecutionTime | Should -BeGreaterOrEqual 0
    }

    It 'treats an attempt finished without Start() as starting when it ended' {
        $attempt = [StepAttempt]::new()

        $attempt.Fail('pre-flight failure')

        $attempt.StartTime | Should -Be $attempt.EndTime
        $attempt.ExecutionTime | Should -Be 0
    }
}
