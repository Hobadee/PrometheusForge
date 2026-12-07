Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    function New-FinishedAttempt {
        param([bool] $Success, [object] $Object = $null, [object] $ErrorValue = $null)
        $attempt = [StepAttempt]::new()
        $attempt.Start()
        if ($Success) { $attempt.Succeed($Object) } else { $attempt.Fail($ErrorValue) }
        return $attempt
    }
}

Describe 'StepItemResult' {
    Context 'construction' {
        It 'starts Pending, with no attempts or output' {
            $result = [StepItemResult]::new()

            $result.Status | Should -Be ([StepStatus]::Pending)
            $result.IsProcessed() | Should -BeFalse
            $result.AttemptCount() | Should -Be 0
            $result.GetLastAttempt() | Should -BeNullOrEmpty
            $result.Object | Should -BeNullOrEmpty
            $result.Error | Should -BeNullOrEmpty
        }

        It 'has no section counts' {
            [StepItemResult]::new().PSObject.Properties['Total'] | Should -BeNullOrEmpty
        }
    }

    Context 'AddAttempt' {
        It 'keeps attempts in order and numbers them from 1' {
            $result = [StepItemResult]::new()
            $first = New-FinishedAttempt $false -ErrorValue 'first'
            $second = New-FinishedAttempt $true -Object 'done'

            $result.AddAttempt($first)
            $result.AddAttempt($second)

            $result.AttemptCount() | Should -Be 2
            $result.Attempts[0] | Should -Be $first
            $first.Number | Should -Be 1
            $second.Number | Should -Be 2
            $result.GetLastAttempt() | Should -Be $second
        }

        It 'does not complete the result by itself' {
            $result = [StepItemResult]::new()

            $result.AddAttempt((New-FinishedAttempt $true))

            $result.IsProcessed() | Should -BeFalse
        }

        It 'rejects a null attempt' {
            $exceptionType = [System.ArgumentNullException]

            { [StepItemResult]::new().AddAttempt($null) } | Should -Throw -ExceptionType $exceptionType
        }
    }

    Context 'RecordTask' {
        It 'succeeds when the final attempt succeeded, copying up its output' {
            $result = [StepItemResult]::new()
            $result.AddAttempt((New-FinishedAttempt $false -ErrorValue 'first'))
            $result.AddAttempt((New-FinishedAttempt $true -Object @{ value = 42 }))

            $result.RecordTask()

            $result.Status | Should -Be ([StepStatus]::Succeeded)
            $result.IsProcessed() | Should -BeTrue
            $result.Success | Should -BeTrue
            $result.Object.value | Should -Be 42
            $result.Error | Should -BeNullOrEmpty
        }

        It 'fails when the final attempt failed, copying up its error' {
            $result = [StepItemResult]::new()
            $result.AddAttempt((New-FinishedAttempt $false -ErrorValue 'nope'))

            $result.RecordTask()

            $result.Status | Should -Be ([StepStatus]::Failed)
            $result.Success | Should -BeFalse
            $result.Error | Should -Be 'nope'
        }

        It 'fails when there were no attempts' {
            $result = [StepItemResult]::new()

            $result.RecordTask()

            $result.Status | Should -Be ([StepStatus]::Failed)
            $result.Success | Should -BeFalse
        }
    }
}
