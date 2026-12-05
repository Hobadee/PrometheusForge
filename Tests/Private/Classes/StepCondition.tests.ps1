Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    . (Join-Path $PSScriptRoot '../../Helpers/ConsoleCapture.ps1')

    # Skips log at Debug; discard terminal output so it doesn't clutter the test results.
    $script:capture = Start-ConsoleCapture
}

AfterAll {
    [void] (Stop-ConsoleCapture $script:capture)
}


Describe 'StepCondition' {
    BeforeEach {
        [Variables]::Reset()
        [Log]::Reset()
        $script:vars = [Variables]::GetInstance()
    }

    Context 'Constructor' {
        It 'accepts $null as no condition' {
            $condition = [StepCondition]::new($null)

            $condition.Expression | Should -Be ''
            $condition.IsEmpty() | Should -BeTrue
        }

        It 'stores a string expression as given, without expanding it' {
            $condition = [StepCondition]::new('"{{ dept }}" -eq "Sales"')

            $condition.Expression | Should -Be '"{{ dept }}" -eq "Sales"'
            $condition.IsEmpty() | Should -BeFalse
        }

        It 'stores the owner name' {
            $condition = [StepCondition]::new('$true', 'Buy phone')

            $condition.Owner | Should -Be 'Buy phone'
        }

        It 'throws on a non-string value: <name>' -ForEach @(
            @{ name = 'bool';      value = $true }
            @{ name = 'int';       value = 5 }
            @{ name = 'hashtable'; value = @{ var = $null } }
            @{ name = 'array';     value = @('a', 'b') }
        ) {
            $exceptionType = [System.ArgumentException]

            { [StepCondition]::new($value) } | Should -Throw -ExceptionType $exceptionType
        }

        It 'names the owner and the actual type in the non-string error' {
            { [StepCondition]::new($true, 'Buy phone') } |
                Should -Throw -ExpectedMessage "*Step 'Buy phone'*[System.Boolean]*"
        }
    }

    Context 'IsEmpty' {
        It 'is true for <name>' -ForEach @(
            @{ name = 'null';       value = $null }
            @{ name = 'empty';      value = '' }
            @{ name = 'whitespace'; value = "  `t " }
        ) {
            [StepCondition]::new($value).IsEmpty() | Should -BeTrue
        }

        It 'is false for a template that might expand to empty' {
            [StepCondition]::new('{{ flag }}').IsEmpty() | Should -BeFalse
        }
    }

    Context 'Render' {
        It 'expands template tokens from the given variables' {
            $script:vars.Set('dept', 'Sales')

            [StepCondition]::new('"{{ dept }}" -eq "Sales"').Render($script:vars) | Should -Be '"Sales" -eq "Sales"'
        }

        It 'expands missing variables to empty strings' {
            [StepCondition]::new('"{{ missing }}" -eq ""').Render($script:vars) | Should -Be '"" -eq ""'
        }
    }

    Context 'ShouldRun - empty values' {
        It 'runs when the expression is empty before expansion: <name>' -ForEach @(
            @{ name = 'null';       value = $null }
            @{ name = 'empty';      value = '' }
            @{ name = 'whitespace'; value = '   ' }
        ) {
            [StepCondition]::new($value).ShouldRun($script:vars) | Should -BeTrue
        }

        It 'skips when the expression is empty only after expansion' {
            [StepCondition]::new('{{ flag }}').ShouldRun($script:vars) | Should -BeFalse
        }

        It 'skips when the expression is whitespace only after expansion' {
            [StepCondition]::new(' {{ flag }} ').ShouldRun($script:vars) | Should -BeFalse
        }
    }

    Context 'ShouldRun - evaluation' {
        It 'returns <expected> for <expression>' -ForEach @(
            @{ expression = '$true';                                expected = $true }
            @{ expression = '$false';                               expected = $false }
            @{ expression = '"{{ dept }}" -eq "Sales"';             expected = $true }
            @{ expression = '"{{ dept }}" -eq "HR"';                expected = $false }
            @{ expression = '{{ count }} -gt 5';                    expected = $true }
            @{ expression = '{{ count }} -lt 5';                    expected = $false }
            @{ expression = '${{ flag }}';                          expected = $true }
            @{ expression = '-not ${{ flag }}';                     expected = $false }
            @{ expression = '"{{ dept }}" -like "S*" -and {{ count }} -ge 7'; expected = $true }
            @{ expression = '"{{ missing }}" -eq ""';               expected = $true }
            @{ expression = '"{{ user.name }}" -eq "Ada"';          expected = $true }
        ) {
            $script:vars.Set('dept', 'Sales')
            $script:vars.Set('count', 7)
            $script:vars.Set('flag', $true)
            $script:vars.Set('user', @{ name = 'Ada' })

            [StepCondition]::new($expression).ShouldRun($script:vars) | Should -Be $expected
        }

        It 'uses the Variables singleton when no variables are passed' {
            [Variables]::GetInstance().Set('dept', 'Sales')

            [StepCondition]::new('"{{ dept }}" -eq "Sales"').ShouldRun() | Should -BeTrue
        }

        It 'evaluates against the variables at call time, not construction time' {
            $condition = [StepCondition]::new('"{{ dept }}" -eq "Sales"')
            $script:vars.Set('dept', 'HR')
            $condition.ShouldRun($script:vars) | Should -BeFalse

            $script:vars.Set('dept', 'Sales')
            $condition.ShouldRun($script:vars) | Should -BeTrue
        }
    }

    Context 'ShouldRun - strict [bool] result' {
        It 'throws when the expression outputs <name>' -ForEach @(
            @{ name = 'a string';             expression = '"yes"' }
            @{ name = 'the string False';     expression = '"False"' }
            @{ name = 'a number';             expression = '1' }
            @{ name = '$null';                expression = '$null' }
            @{ name = 'nothing';              expression = '$x = 1' }
            @{ name = 'several bools';        expression = '$true; $true' }
            @{ name = 'an array of one bool'; expression = ',@($true)' }
        ) {
            $exceptionType = [System.InvalidOperationException]

            { [StepCondition]::new($expression).ShouldRun($script:vars) } |
                Should -Throw -ExceptionType $exceptionType -ExpectedMessage '*exactly one `[bool`]*'
        }

        It 'throws when a bare boolean variable renders as a command name' {
            # {{ flag }} renders as True, which PowerShell runs as a command.  Users need ${{ flag }}.
            $script:vars.Set('flag', $true)
            $exceptionType = [System.InvalidOperationException]

            { [StepCondition]::new('{{ flag }}').ShouldRun($script:vars) } | Should -Throw -ExceptionType $exceptionType
        }
    }

    Context 'ShouldRun - errors are fatal' {
        It 'throws on a parse error' {
            $exceptionType = [System.InvalidOperationException]

            { [StepCondition]::new('1 -eq (').ShouldRun($script:vars) } |
                Should -Throw -ExceptionType $exceptionType -ExpectedMessage '*failed to parse*'
        }

        It 'throws when the expression throws' {
            $exceptionType = [System.InvalidOperationException]

            { [StepCondition]::new('throw "boom"').ShouldRun($script:vars) } |
                Should -Throw -ExceptionType $exceptionType -ExpectedMessage '*threw while evaluating*boom*'
        }

        It 'throws when the expression writes a non-terminating error' {
            $exceptionType = [System.InvalidOperationException]

            { [StepCondition]::new('Write-Error "nope"; $true').ShouldRun($script:vars) } |
                Should -Throw -ExceptionType $exceptionType -ExpectedMessage '*threw while evaluating*nope*'
        }

        It 'keeps the original error as the inner exception' {
            try {
                [StepCondition]::new('throw "boom"').ShouldRun($script:vars)
            }
            catch {
                $caught = $_.Exception
            }

            $caught.InnerException | Should -Not -BeNullOrEmpty
            $caught.InnerException.Message | Should -Be 'boom'
        }

        It 'includes the owner and rendered expression in the error' {
            $script:vars.Set('dept', 'Sales')

            { [StepCondition]::new('"{{ dept }}" -eq', 'Buy phone').ShouldRun($script:vars) } |
                Should -Throw -ExpectedMessage "*Step 'Buy phone'*Rendered as: `"Sales`" -eq"
        }
    }

    Context 'ShouldRun - skip logging' {
        It 'logs a skip at Debug with the owner and rendered expression' {
            $script:vars.Set('dept', 'HR')

            [void] [StepCondition]::new('"{{ dept }}" -eq "Sales"', 'Buy phone').ShouldRun($script:vars)

            $entries = [Log]::GetEntries().WhereLevel([LogLevel]::Debug).Search("Step 'Buy phone' skipped")
            $entries.Count() | Should -Be 1
            $entries.GetCurrentItem().GetMessage() | Should -BeLike '*"HR" -eq "Sales"'
        }

        It 'logs a skip at Debug when the expression renders empty' {
            [void] [StepCondition]::new('{{ flag }}', 'Buy phone').ShouldRun($script:vars)

            $entries = [Log]::GetEntries().WhereLevel([LogLevel]::Debug).Search("Step 'Buy phone' skipped")
            $entries.Count() | Should -Be 1
            $entries.GetCurrentItem().GetMessage() | Should -BeLike '*rendered to an empty string*'
        }

        It 'does not log a skip when the step runs' {
            [void] [StepCondition]::new('$true', 'Buy phone').ShouldRun($script:vars)

            [Log]::GetEntries().Search('skipped').Count() | Should -Be 0
        }
    }
}
