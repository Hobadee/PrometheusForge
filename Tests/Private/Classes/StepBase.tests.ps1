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


Describe 'StepBase construction' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'stores the name, slug and config' {
        $config = @{ type = 'section'; name = 'Root'; slug = 'root' }
        $item = [StepBase]::new($config)

        $item.name | Should -Be 'Root'
        $item.slug | Should -Be 'root'
        $item.config | Should -Be $config
    }

    It 'leaves the name empty when none is configured' {
        [StepBase]::new(@{ slug = 'root' }).name | Should -BeNullOrEmpty
    }

    It 'rejects an invalid slug: <Description>' -ForEach @(
        @{ Description = 'missing'; Slug = $null }
        @{ Description = 'empty'; Slug = '' }
        @{ Description = 'contains a space'; Slug = 'not valid' }
        @{ Description = 'not a string'; Slug = 5 }
    ) {
        $exceptionType = [System.ArgumentException]

        { [StepBase]::new(@{ name = 'Root'; slug = $Slug }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'rejects a null config' {
        $exceptionType = [System.ArgumentException]

        { [StepBase]::new($null) } | Should -Throw -ExceptionType $exceptionType
    }
}

Describe 'StepBase Process' {
    It 'must be overridden' {
        $exceptionType = [System.NotImplementedException]

        { [StepBase]::new(@{ slug = 'root' }).Process() } | Should -Throw -ExceptionType $exceptionType
    }
}

# StepBase is abstract: it leaves $result as $null, and each subclass sets its own result type
# ([StepItemResult]/[StepSectionResult]) in its constructor.  To test the base class's own result
# handling without involving a subclass, the tests below set a plain [StepResult] by hand.
Describe 'StepBase results' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'has no result of its own, and is not processed' {
        $item = [StepBase]::new(@{ slug = 'root' })

        $item.result | Should -BeNullOrEmpty
        $item.IsProcessed() | Should -BeFalse
        $item.GetResult() | Should -BeNullOrEmpty
    }

    It 'is not processed while its result is Pending' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.result = [StepResult]::new()  # Set by hand; see the note above this Describe.

        $item.IsProcessed() | Should -BeFalse
        $item.GetResult() | Should -BeNullOrEmpty
    }

    It 'is processed and returns its result once a result is recorded' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.result = [StepResult]::new()  # Set by hand; see the note above this Describe.
        $item.result.RecordSkip('because')

        $item.IsProcessed() | Should -BeTrue
        $item.GetResult() | Should -Be $item.result
    }

    It 'registers the result object as a variable when config.result is set' {
        $item = [StepBase]::new(@{ slug = 'root'; result = 'rootResult' })
        $item.result = [StepResult]::new()  # Set by hand; see the note above this Describe.
        $item.result.RecordSkip('because')
        $item.PublishResult()

        [Variables]::GetInstance().Get('rootResult') | Should -Be $item.result
    }

    It 'does not register a variable when config.result is not set' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.result = [StepResult]::new()  # Set by hand; see the note above this Describe.
        $item.result.RecordSkip('because')
        $item.PublishResult()

        [Variables]::GetInstance().HasKey('result') | Should -BeFalse
    }

    It 'gives each kind of item its own result type: <Type>' -ForEach @(
        @{ Type = 'StepSection'; New = { [StepSection]::new(@{ type = 'section'; slug = 'section' }) }; ResultType = 'StepSectionResult' }
        @{ Type = 'StepItem'; New = { [StepItem]::new(@{ type = 'step'; slug = 'step'; defer_binding = $true }) }; ResultType = 'StepItemResult' }
    ) {
        $item = & $New

        $item.result.GetType().Name | Should -Be $ResultType
    }
}

# As above, these set a plain [StepResult] by hand, since StepBase leaves $result for subclasses to set.
Describe 'StepBase Skip' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'marks the item as skipped, with the given reason' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.result = [StepResult]::new()

        $item.Skip('because')

        $item.IsProcessed() | Should -BeTrue
        $item.GetResult().Status | Should -Be ([StepStatus]::Skipped)
        $item.GetResult().SkipReason | Should -Be 'because'
        $item.GetResult().success | Should -BeNullOrEmpty
    }

    It 'uses "parent skipped" as the reason when none is given' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.result = [StepResult]::new()

        $item.Skip()

        $item.GetResult().SkipReason | Should -Be 'parent skipped'
    }

    It 'registers the skipped result as a variable when config.result is set' {
        $item = [StepBase]::new(@{ slug = 'root'; result = 'rootResult' })
        $item.result = [StepResult]::new()

        $item.Skip('because')

        [Variables]::GetInstance().Get('rootResult').Status | Should -Be ([StepStatus]::Skipped)
    }
}

Describe 'StepBase tags' {
    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
    }

    It 'populates tags from the item config' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('a', 'b') })
        $item.tags.GetTags() | Should -Contain 'a'
        $item.tags.GetTags() | Should -Contain 'b'
    }

    It 'defaults to an empty tags collection when none are configured' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root' })
        $item.tags.Count() | Should -Be 0
    }
}

Describe 'StepBase checkConditionals' {
    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
    }

    It 'runs when tags match neither include nor exclude' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('other') })
        [Variables]::GetInstance().AddIncludeTag('include')
        [Variables]::GetInstance().AddExcludeTag('exclude')
        $item.checkConditionals() | Should -BeTrue
    }

    It 'skips when tags match exclude only' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('exclude') })
        [Variables]::GetInstance().AddExcludeTag('exclude')
        $item.checkConditionals() | Should -BeFalse
    }

    It 'runs when tags match include only' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('include') })
        [Variables]::GetInstance().AddIncludeTag('include')
        [Variables]::GetInstance().AddExcludeTag('exclude')
        $item.checkConditionals() | Should -BeTrue
    }

    It 'runs when tags match both include and exclude and tagsPrecedence is unset' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('shared') })
        [Variables]::GetInstance().AddIncludeTag('shared')
        [Variables]::GetInstance().AddExcludeTag('shared')
        $item.checkConditionals() | Should -BeTrue
    }

    It 'runs when tags match both include and exclude and tagsPrecedence is include' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('shared') })
        [Variables]::GetInstance().AddIncludeTag('shared')
        [Variables]::GetInstance().AddExcludeTag('shared')
        [Variables]::GetInstance().Set('tagsPrecedence', 'include')
        $item.checkConditionals() | Should -BeTrue
    }

    It 'skips when tags match both include and exclude and tagsPrecedence is exclude' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; tags = @('shared') })
        [Variables]::GetInstance().AddIncludeTag('shared')
        [Variables]::GetInstance().AddExcludeTag('shared')
        [Variables]::GetInstance().Set('tagsPrecedence', 'exclude')
        $item.checkConditionals() | Should -BeFalse
    }

    Context 'when conditions' {
        BeforeAll {
            function New-WhenItem {
                param([object] $When, [string[]] $Tags = @())
                return @{
                    type = 'section'
                    name = 'Conditional'
                    slug = 'conditional'
                    tags = $Tags
                    when = $When
                }
            }
        }

        It 'runs an item with no when' {
            [StepBase]::new((New-WhenItem $null)).checkConditionals() | Should -BeTrue
        }

        It 'runs an item whose when is true' {
            [StepBase]::new((New-WhenItem '$true')).checkConditionals() | Should -BeTrue
        }

        It 'skips an item whose when is false' {
            [StepBase]::new((New-WhenItem '$false')).checkConditionals() | Should -BeFalse
        }

        It 'skips an item whose when renders empty' {
            [StepBase]::new((New-WhenItem '{{ flag }}')).checkConditionals() | Should -BeFalse
        }

        It 'expands the when expression from the Variables singleton at check time' {
            $item = [StepBase]::new((New-WhenItem '"{{ dept }}" -eq "Sales"'))

            [Variables]::GetInstance().Set('dept', 'HR')
            $item.checkConditionals() | Should -BeFalse

            [Variables]::GetInstance().Set('dept', 'Sales')
            $item.checkConditionals() | Should -BeTrue
        }

        It 'skips on tags without evaluating when' {
            # The when would throw if evaluated.
            $item = [StepBase]::new((New-WhenItem 'throw "should not be evaluated"' @('exclude')))
            [Variables]::GetInstance().AddExcludeTag('exclude')

            $item.checkConditionals() | Should -BeFalse
        }

        It 'skips when tags pass but when is false' {
            $item = [StepBase]::new((New-WhenItem '$false' @('include')))
            [Variables]::GetInstance().AddIncludeTag('include')

            $item.checkConditionals() | Should -BeFalse
        }

        It 'throws when the when expression is invalid' {
            $item = [StepBase]::new((New-WhenItem '"not a bool"'))
            $exceptionType = [System.InvalidOperationException]

            { $item.checkConditionals() } | Should -Throw -ExceptionType $exceptionType
        }
    }
}

Describe 'StepBase condition' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'gets an empty condition when no when is configured' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root' })

        $item.condition | Should -BeOfType ([StepCondition])
        $item.condition.IsEmpty() | Should -BeTrue
    }

    It 'stores the raw, unexpanded when expression' {
        $item = [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = '"{{ dept }}" -eq "Sales"' })

        $item.condition.Expression | Should -Be '"{{ dept }}" -eq "Sales"'
    }

    It 'uses the name as the condition owner, falling back to the slug' {
        [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = '$true' }).condition.Owner | Should -Be 'Root'
        [StepBase]::new(@{ type = 'section'; slug = 'root'; when = '$true' }).condition.Owner | Should -Be 'root'
    }

    It 'throws at construction when when is not a string' {
        $exceptionType = [System.ArgumentException]

        { [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = $true }) } |
            Should -Throw -ExceptionType $exceptionType -ExpectedMessage "*'Root'*"
    }

    It 'does not evaluate the condition at construction' {
        # Would throw if evaluated; construction must not touch it.
        { [StepBase]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = 'throw "evaluated too early"' }) } |
            Should -Not -Throw
    }
}
