Using Module "../../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    . (Join-Path $PSScriptRoot '../../Helpers/ConsoleCapture.ps1')

    # Steps log through [System.Console]::Out, which Pester does not capture; discard it so
    # expected warnings and errors from these tests don't clutter the test output.
    $script:capture = Start-ConsoleCapture
}

AfterAll {
    [void] (Stop-ConsoleCapture $script:capture)
}


Describe 'StepsTree configuration overlays' {
    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
    }

    It 'replaces a matching step with the requested step configuration' {
        $rootConfig = @{
            type = 'section'
            name = 'Root'
            slug = 'root'
            items = @(
                @{
                    type = 'step'
                    name = 'Request replacement'
                    slug = 'request-replacement'
                    plugin = 'TextOutput'
                    parameters = @{ message = 'requesting replacement'; level = 'Info' }
                },
                @{
                    type = 'step'
                    name = 'Target'
                    slug = 'target'
                    plugin = 'TextOutput'
                    result = 'originalResult'
                    parameters = @{ message = 'original'; level = 'Info' }
                }
            )
        }
        $replacementConfig = @{
            type = 'step'
            name = 'Target'
            slug = 'target'
            plugin = 'TextOutput'
            result = 'replacementResult'
            parameters = @{ message = 'replacement'; level = 'Info' }
        }

        $tree = [StepsTree]::new($rootConfig)
        $requestingStep = [Steps]::GetInstance().Get('request-replacement')
        $requestingStep.plugin.Api.Configuration.RequestOverlay('target', $replacementConfig)

        $tree.Process() | Should -BeTrue

        $configuration = [Variables]::GetInstance()
        $configuration.HasKey('originalResult') | Should -BeFalse
        $configuration.Get('replacementResult').success | Should -BeTrue
        [Steps]::GetInstance().Get('target').config.parameters.message | Should -Be 'replacement'
    }
}

Describe 'StepsTree construction' {
    BeforeAll {
        # Other test files reset the plugin registry singleton; make sure the plugin these tests rely on exists.
        [taskPluginRegistry]::GetInstance().RegisterPlugin([TextOutput])
    }

    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
    }

    It 'rejects an invalid slug: <Description>' -ForEach @(
        @{ Description = 'missing'; Slug = $null }
        @{ Description = 'empty'; Slug = '' }
        @{ Description = 'contains a space'; Slug = 'not valid' }
        @{ Description = 'not a string'; Slug = 5 }
    ) {
        $exceptionType = [System.ArgumentException]

        { [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = $Slug }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'stores the slug, with the name on its registered item' {
        $tree = [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root' })

        $tree.slug | Should -Be 'root'
        $tree.GetItem().name | Should -Be 'Root'
    }

    It 'leaves the name empty when none is configured' {
        [StepsTree]::new(@{ type = 'section'; slug = 'root' }).GetItem().name | Should -BeNullOrEmpty
    }

    It 'registers a StepItem for step nodes and a StepSection for sections' {
        $null = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{ type = 'step'; name = 'Child'; slug = 'child'; plugin = 'TextOutput'; parameters = @{ message = 'hi'; level = 'Trace' } }
            )
        })

        [Steps]::GetInstance().Get('child') -is [StepItem] | Should -BeTrue
        [Steps]::GetInstance().Get('root') -is [StepSection] | Should -BeTrue
    }

    It 'rejects a node with no type' {
        $exceptionType = [System.ArgumentException]

        { [StepsTree]::new(@{ name = 'Root'; slug = 'root' }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'rejects an unsupported type' {
        $exceptionType = [System.ArgumentException]

        { [StepsTree]::new(@{ type = 'stpe'; slug = 'root' }) } | Should -Throw -ExceptionType $exceptionType
    }

    It 'rejects a section that reuses another section''s slug' {
        $exceptionType = [System.ArgumentException]

        {
            [StepsTree]::new(@{
                type  = 'section'
                slug  = 'root'
                items = @(
                    @{ type = 'section'; slug = 'dup' }
                    @{ type = 'section'; slug = 'dup' }
                )
            })
        } | Should -Throw -ExceptionType $exceptionType
    }

    It 'rejects a section that reuses a step''s slug' {
        $exceptionType = [System.ArgumentException]

        {
            [StepsTree]::new(@{
                type  = 'section'
                slug  = 'root'
                items = @(
                    @{ type = 'step'; slug = 'dup'; plugin = 'TextOutput'; parameters = @{ message = 'hi'; level = 'Trace' } }
                    @{ type = 'section'; slug = 'dup' }
                )
            })
        } | Should -Throw -ExceptionType $exceptionType
    }

    It 'throws from GetItem() when nothing is registered for its slug' {
        $tree = [StepsTree]::new(@{ type = 'section'; slug = 'root' })
        [Steps]::Reset()
        $exceptionType = [System.InvalidOperationException]

        { $tree.GetItem() } | Should -Throw -ExceptionType $exceptionType
    }

    It 'unregisters every step and section in the subtree on Remove()' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            slug  = 'root'
            items = @(
                @{ type = 'section'; slug = 'inner'; items = @(@{ type = 'step'; slug = 'leaf'; plugin = 'TextOutput'; parameters = @{ message = 'hi'; level = 'Trace' } }) }
            )
        })

        $tree.Remove()

        [Steps]::GetInstance().Exists('root') | Should -BeFalse
        [Steps]::GetInstance().Exists('inner') | Should -BeFalse
        [Steps]::GetInstance().Exists('leaf') | Should -BeFalse
    }

    It 'builds nested children in order' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{ type = 'section'; name = 'First'; slug = 'first'; items = @(@{ type = 'section'; name = 'Grandchild'; slug = 'grandchild' }) }
                @{ type = 'section'; name = 'Second'; slug = 'second' }
            )
        })

        $tree.Count() | Should -Be 2
        $tree.children[0].slug | Should -Be 'first'
        $tree.children[1].slug | Should -Be 'second'
        $tree.children[0].Count() | Should -Be 1
        $tree.children[0].children[0].slug | Should -Be 'grandchild'
    }

    It 'has no children when items are not configured' {
        [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root' }).Count() | Should -Be 0
    }

    It 'accepts a when condition on a section' {
        $tree = [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = '$true' })

        $tree.GetItem().condition.Expression | Should -Be '$true'
    }

    It 'allows an empty when on a section: <Description>' -ForEach @(
        @{ Description = 'null'; When = $null }
        @{ Description = 'empty'; When = '' }
        @{ Description = 'whitespace'; When = '  ' }
    ) {
        { [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = $When }) } | Should -Not -Throw
    }

    It 'rejects a non-string when on a section' {
        $exceptionType = [System.ArgumentException]

        { [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = $true }) } |
            Should -Throw -ExceptionType $exceptionType
    }
}

Describe 'StepsTree children and enumeration' {
    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
        $script:tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{ type = 'section'; name = 'One'; slug = 'one' }
                @{ type = 'section'; name = 'Two'; slug = 'two' }
                @{ type = 'section'; name = 'Three'; slug = 'three' }
            )
        })
    }

    Context 'Add' {
        It 'appends a child node' {
            $script:tree.Add([StepsTree]::new(@{ type = 'section'; name = 'Four'; slug = 'four' }))

            $script:tree.Count() | Should -Be 4
            $script:tree.children[3].slug | Should -Be 'four'
        }

        It 'throws when the child is null' {
            $exceptionType = [System.ArgumentNullException]

            { $script:tree.Add($null) } | Should -Throw -ExceptionType $exceptionType
            $script:tree.Count() | Should -Be 3
        }
    }

    Context 'Enumeration' {
        It 'enumerates children in insertion order' {
            $slugs = foreach ($child in $script:tree) { $child.slug }

            $slugs | Should -Be @('one', 'two', 'three')
        }

        It 'returns an enumerator over the children' {
            $enumerator = $script:tree.GetEnumerator()

            $enumerator.MoveNext() | Should -BeTrue
            $enumerator.Current.slug | Should -Be 'one'
        }
    }

    Context 'GetCurrentItem / SetCurrentIndex' {
        It 'defaults to the first child' {
            $script:tree.GetCurrentItem().slug | Should -Be 'one'
        }

        It 'selects the child at the given index' {
            $script:tree.SetCurrentIndex(2)

            $script:tree.currentIndex | Should -Be 2
            $script:tree.GetCurrentItem().slug | Should -Be 'three'
        }

        It 'rejects an index of <Index>' -ForEach @(
            @{ Index = -1 }
            @{ Index = 3 }
            @{ Index = 100 }
        ) {
            $exceptionType = [System.ArgumentOutOfRangeException]

            { $script:tree.SetCurrentIndex($Index) } | Should -Throw -ExceptionType $exceptionType
            $script:tree.currentIndex | Should -Be 0
        }

        It 'throws from GetCurrentItem when there are no children' {
            $empty = [StepsTree]::new(@{ type = 'section'; name = 'Empty'; slug = 'empty' })
            $exceptionType = [System.InvalidOperationException]

            { $empty.GetCurrentItem() } | Should -Throw -ExceptionType $exceptionType
        }
    }
}

Describe 'StepsTree Process' {
    BeforeAll {
        # Other test files reset the plugin registry singleton; make sure the plugins these tests rely on exists.
        $registry = [taskPluginRegistry]::GetInstance()
        $registry.RegisterPlugin([TextOutput])
        $registry.RegisterPlugin([ImportConfig])

        function New-OutputStep {
            param([string] $Slug, [string] $Result)
            return @{
                type       = 'step'
                name       = "Output $Slug"
                slug       = $Slug
                plugin     = 'TextOutput'
                result     = $Result
                parameters = @{ message = "message from $Slug"; level = 'Trace' }
            }
        }

        function New-FailingStep {
            # ImportConfig fails at execution time because the source file does not exist.
            param([string] $Slug, [string] $Result)
            return @{
                type       = 'step'
                name       = "Failing $Slug"
                slug       = $Slug
                plugin     = 'ImportConfig'
                result     = $Result
                retry      = @{ retries = 1; delay = 0 }
                parameters = @{ URI = (Join-Path $TestDrive 'does-not-exist.yaml'); SourcePluginName = 'yamlSource' }
            }
        }
    }

    BeforeEach {
        [Steps]::Reset()
        [Variables]::Reset()
        [PendingOverlays]::Reset()
    }

    It 'succeeds for a section without a step of its own' {
        $tree = [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root' })

        $tree.Process() | Should -BeTrue
    }

    It 'runs child steps and reports success' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-OutputStep 'a' 'resultA'), (New-OutputStep 'b' 'resultB'))
        })

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('resultA').success | Should -BeTrue
        [Variables]::GetInstance().Get('resultB').success | Should -BeTrue
    }

    It 'skips the node and all of its children when conditionals are not met' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{ type = 'section'; name = 'Skipped'; slug = 'skipped'; tags = @('skip'); items = @((New-OutputStep 'inner' 'innerResult')) }
                (New-OutputStep 'outer' 'outerResult')
            )
        })
        [Variables]::GetInstance().AddExcludeTag('skip')

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('innerResult').Status | Should -Be ([StepStatus]::Skipped)
        [Variables]::GetInstance().Get('outerResult').success | Should -BeTrue
    }

    It 'skips a step whose when is false, without failing, and still runs its siblings' {
        $skipped = New-OutputStep 'skipped' 'skippedResult'
        $skipped.when = '$false'
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @($skipped, (New-OutputStep 'after' 'afterResult'))
        })

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('skippedResult').Status | Should -Be ([StepStatus]::Skipped)
        [Variables]::GetInstance().Get('skippedResult').SkipReason | Should -Be "Didn't Meet Conditionals"
        [Steps]::GetInstance().Get('skipped').IsProcessed() | Should -BeTrue
        [Variables]::GetInstance().Get('afterResult').success | Should -BeTrue
    }

    It 'evaluates when after earlier steps have run (late binding): <Description>' -ForEach @(
        @{ Description = 'runs on an earlier success'; When = '${{ firstResult.success }}'; Runs = $true }
        @{ Description = 'skips on an earlier success'; When = '-not ${{ firstResult.success }}'; Runs = $false }
    ) {
        $second = New-OutputStep 'second' 'secondResult'
        $second.when = $When
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-OutputStep 'first' 'firstResult'), $second)
        })

        $tree.Process() | Should -BeTrue

        ([Variables]::GetInstance().Get('secondResult').Status -eq [StepStatus]::Succeeded) | Should -Be $Runs
    }

    It 'stops the run when a when expression is invalid' {
        $broken = New-OutputStep 'broken' 'brokenResult'
        $broken.when = '"not a bool"'
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @($broken, (New-OutputStep 'after' 'afterResult'))
        })
        $exceptionType = [System.InvalidOperationException]

        { $tree.Process() } | Should -Throw -ExceptionType $exceptionType
        [Variables]::GetInstance().HasKey('afterResult') | Should -BeFalse
    }

    It 'skips a section and its whole subtree when the section''s when is false' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{
                    type  = 'section'; name = 'Skipped'; slug = 'skipped'; when = '$false'; result = 'skippedSectionResult'
                    items = @(
                        (New-OutputStep 'inner' 'innerResult')
                        @{ type = 'section'; name = 'Nested'; slug = 'nested'; items = @((New-OutputStep 'deep' 'deepResult')) }
                    )
                }
                (New-OutputStep 'outer' 'outerResult')
            )
        })

        $tree.Process() | Should -BeTrue

        $variables = [Variables]::GetInstance()
        $variables.Get('skippedSectionResult').Status | Should -Be ([StepStatus]::Skipped)
        $variables.Get('skippedSectionResult').SkipReason | Should -Be "Didn't Meet Conditionals"
        $variables.Get('innerResult').Status | Should -Be ([StepStatus]::Skipped)
        $variables.Get('innerResult').SkipReason | Should -Be 'parent skipped'
        $variables.Get('deepResult').Status | Should -Be ([StepStatus]::Skipped)
        $variables.Get('deepResult').SkipReason | Should -Be 'parent skipped'
        [Steps]::GetInstance().Get('nested').GetResult().SkipReason | Should -Be 'parent skipped'
        $variables.Get('outerResult').success | Should -BeTrue

        # Nothing below the skipped section ran
        $variables.Get('innerResult').object | Should -BeNullOrEmpty
        $variables.Get('deepResult').attempts | Should -BeNullOrEmpty
    }

    It 'runs a section''s subtree when the section''s when is true' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            when  = '"{{ dept }}" -eq "Sales"'
            items = @((New-OutputStep 'inner' 'innerResult'))
        })
        [Variables]::GetInstance().Set('dept', 'Sales')

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('innerResult').success | Should -BeTrue
    }

    It 'does not evaluate the when of steps inside a skipped section' {
        # The inner when would throw if evaluated.
        $inner = New-OutputStep 'inner' 'innerResult'
        $inner.when = 'throw "should not be evaluated"'
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            when  = '$false'
            items = @($inner)
        })

        { $tree.Process() } | Should -Not -Throw
    }

    It 'reports failure when the node''s own step fails' {
        $tree = [StepsTree]::new((New-FailingStep 'broken' 'brokenResult'))

        $tree.Process() | Should -BeFalse

        [Variables]::GetInstance().Get('brokenResult').success | Should -BeFalse
    }

    It 'reports failure when a child step fails, but still runs its siblings' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-FailingStep 'broken' 'brokenResult'), (New-OutputStep 'after' 'afterResult'))
        })

        $tree.Process() | Should -BeFalse

        [Variables]::GetInstance().Get('afterResult').success | Should -BeTrue
    }

    It 'propagates a nested failure up through every parent section' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                @{ type = 'section'; name = 'Inner'; slug = 'inner'; items = @((New-FailingStep 'broken' 'brokenResult')) }
            )
        })

        $tree.Process() | Should -BeFalse
    }

    It 'adds API-requested inserts as children and runs them in the same pass' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-OutputStep 'requester' 'requesterResult'))
        })
        $requester = [Steps]::GetInstance().Get('requester')
        $requester.plugin.Api.Configuration.Insert((New-OutputStep 'inserted' 'insertedResult'))

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('insertedResult').success | Should -BeTrue
        [Steps]::GetInstance().Exists('inserted') | Should -BeTrue
        $requester.plugin.Api.Configuration.GetPendingInserts().Count | Should -Be 0
    }

    It 'adds multiple inserts as children in the order Insert() was called' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-OutputStep 'requester' 'requesterResult'))
        })
        $configurationApi = [Steps]::GetInstance().Get('requester').plugin.Api.Configuration
        $configurationApi.Insert(@{ type = 'section'; name = 'Hashtable insert'; slug = 'hashtable-insert'; items = @((New-OutputStep 'one' 'oneResult')) })
        $configurationApi.Insert((New-OutputStep 'explicit' 'explicitResult'))
        $configurationApi.Insert([pscustomobject]@{ type = 'section'; name = 'Object insert'; slug = 'object-insert'; items = @((New-OutputStep 'two' 'twoResult')) })

        $tree.Process() | Should -BeTrue

        $requesterNode = $tree.children[0]
        $requesterNode.children.slug | Should -Be @('hashtable-insert', 'explicit', 'object-insert')
        [Variables]::GetInstance().Get('twoResult').success | Should -BeTrue
    }

    It 'rejects an insert that has no slug' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @((New-OutputStep 'requester' 'requesterResult'))
        })
        [Steps]::GetInstance().Get('requester').plugin.Api.Configuration.Insert(@{ type = 'section'; name = 'No slug' })

        $exceptionType = [System.ArgumentException]
        { $tree.Process() } | Should -Throw -ExceptionType $exceptionType
    }

    It 'uses the registered item''s tags for conditionals' {
        $tree = [StepsTree]::new(@{
            type  = 'section'
            name  = 'Root'
            slug  = 'root'
            items = @(
                ((New-OutputStep 'tagged' 'taggedResult') + @{ tags = @('skip') })
                (New-OutputStep 'untagged' 'untaggedResult')
            )
        })
        [Variables]::GetInstance().AddExcludeTag('skip')

        $tree.Process() | Should -BeTrue

        [Variables]::GetInstance().Get('taggedResult').Status | Should -Be ([StepStatus]::Skipped)
        [Variables]::GetInstance().Get('untaggedResult').success | Should -BeTrue
    }

    Context 'section results' {
        It 'records a successful result with counts once its children have run' {
            $tree = [StepsTree]::new(@{
                type   = 'section'
                name   = 'Root'
                slug   = 'root'
                result = 'rootResult'
                items  = @((New-OutputStep 'a' 'resultA'), (New-OutputStep 'b' 'resultB'))
            })

            $tree.Process() | Should -BeTrue

            $result = [Steps]::GetInstance().GetResult('root')
            $result.success | Should -BeTrue
            $result.total | Should -Be 2
            $result.succeeded | Should -Be 2
            $result.failed | Should -Be 0
            [Variables]::GetInstance().Get('rootResult').success | Should -BeTrue
        }

        It 'records a failed result when a child fails' {
            $tree = [StepsTree]::new(@{
                type  = 'section'
                name  = 'Root'
                slug  = 'root'
                items = @(
                    @{ type = 'section'; name = 'Inner'; slug = 'inner'; items = @((New-FailingStep 'broken' 'brokenResult'), (New-OutputStep 'ok' 'okResult')) }
                )
            })

            $tree.Process() | Should -BeFalse

            $inner = [Steps]::GetInstance().GetResult('inner')
            $inner.success | Should -BeFalse
            $inner.succeeded | Should -Be 1
            $inner.failed | Should -Be 1

            $root = [Steps]::GetInstance().GetResult('root')
            $root.success | Should -BeFalse
            $root.total | Should -Be 1
            $root.failed | Should -Be 1
        }

        It 'records an empty section as a success' {
            $tree = [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root' })

            $tree.Process() | Should -BeTrue

            [Steps]::GetInstance().GetResult('root').success | Should -BeTrue
            [Steps]::GetInstance().GetResult('root').total | Should -Be 0
        }

        It 'marks a section skipped by conditionals as processed (#28)' {
            $tree = [StepsTree]::new(@{
                type  = 'section'
                name  = 'Root'
                slug  = 'root'
                items = @(@{ type = 'section'; name = 'Skipped'; slug = 'skipped'; tags = @('skip') })
            })
            [Variables]::GetInstance().AddExcludeTag('skip')

            $tree.Process() | Should -BeTrue

            [Steps]::GetInstance().IsProcessed('skipped') | Should -BeTrue
            [Steps]::GetInstance().GetResult('skipped').Status | Should -Be ([StepStatus]::Skipped)
        }

        It 'counts skipped children separately, not as successes' {
            $tree = [StepsTree]::new(@{
                type  = 'section'
                name  = 'Root'
                slug  = 'root'
                items = @(
                    ((New-OutputStep 'tagged' 'taggedResult') + @{ tags = @('skip') })
                    @{ type = 'section'; name = 'Skipped'; slug = 'skipped'; tags = @('skip'); items = @((New-OutputStep 'inner' 'innerResult')) }
                    (New-OutputStep 'ran' 'ranResult')
                )
            })
            [Variables]::GetInstance().AddExcludeTag('skip')

            $tree.Process() | Should -BeTrue

            $result = [Steps]::GetInstance().GetResult('root')
            $result.Status | Should -Be ([StepStatus]::Succeeded)
            $result.total | Should -Be 1
            $result.succeeded | Should -Be 1
            $result.failed | Should -Be 0
            $result.skipped | Should -Be 2
        }

        It 'returns $null from Process() for a node skipped by conditionals' {
            $tree = [StepsTree]::new(@{ type = 'section'; name = 'Root'; slug = 'root'; when = '$false' })

            $tree.Process() | Should -BeNullOrEmpty
            [Steps]::GetInstance().GetResult('root').Status | Should -Be ([StepStatus]::Skipped)
        }

        It 'leaves overlays aimed inside a skipped section queued, and the skipped node in place' {
            $tree = [StepsTree]::new(@{
                type  = 'section'
                name  = 'Root'
                slug  = 'root'
                items = @(@{ type = 'section'; name = 'Skipped'; slug = 'skipped'; when = '$false'; items = @((New-OutputStep 'inner' 'innerResult')) })
            })
            $original = [Steps]::GetInstance().Get('inner')
            [PendingOverlays]::GetInstance().Request('inner', (New-OutputStep 'inner' 'replacedResult'))

            $tree.Process() | Should -BeTrue

            [PendingOverlays]::GetInstance().HasOverlay('inner') | Should -BeTrue
            [Steps]::GetInstance().Get('inner') | Should -Be $original
            [Variables]::GetInstance().HasKey('replacedResult') | Should -BeFalse
        }
    }

    Context 'requested overlays' {
        BeforeEach {
            $script:tree = [StepsTree]::new(@{
                type  = 'section'
                name  = 'Root'
                slug  = 'root'
                items = @((New-OutputStep 'requester' 'requesterResult'), (New-OutputStep 'target' 'targetResult'))
            })
            $script:api = [Steps]::GetInstance().Get('requester').plugin.Api
        }

        It 'rejects a null overlay value' {
            $exceptionType = [System.ArgumentNullException]

            { $script:api.Configuration.RequestOverlay('target', $null) } | Should -Throw -ExceptionType $exceptionType
        }

        It 'rejects an overlay whose slug differs from the requested key' {
            $exceptionType = [System.ArgumentException]

            { $script:api.Configuration.RequestOverlay('target', (New-OutputStep 'different' 'differentResult')) } | Should -Throw -ExceptionType $exceptionType
        }

        It 'leaves an overlay queued, without throwing, when its target slug is never visited' {
            $script:api.Configuration.RequestOverlay('ghost', (New-OutputStep 'ghost' 'ghostResult'))

            $script:tree.Process() | Should -BeTrue

            [PendingOverlays]::GetInstance().HasOverlay('ghost') | Should -BeTrue
        }

        It 'applies a [StepItem]-shaped overlay in place and clears it once applied' {
            $script:api.Configuration.RequestOverlay('target', (New-OutputStep 'target' 'replacedResult'))

            $script:tree.Process() | Should -BeTrue

            [PendingOverlays]::GetInstance().HasOverlay('target') | Should -BeFalse
            [Variables]::GetInstance().HasKey('targetResult') | Should -BeFalse
            [Variables]::GetInstance().Get('replacedResult').success | Should -BeTrue
        }

        It 'uses the when condition from a [StepItem]-shaped overlay' {
            $replacement = New-OutputStep 'target' 'replacedResult'
            $replacement.when = '$false'
            $script:api.Configuration.RequestOverlay('target', $replacement)

            $script:tree.Process() | Should -BeTrue

            [Variables]::GetInstance().HasKey('targetResult') | Should -BeFalse
            [Variables]::GetInstance().Get('replacedResult').Status | Should -Be ([StepStatus]::Skipped)
        }

        It 'uses the when condition from a [StepsTree]-shaped overlay, skipping its subtree' {
            $script:api.Configuration.RequestOverlay('target', @{
                    type  = 'section'
                    name  = 'Replacement target'
                    slug  = 'target'
                    when  = '$false'
                    items = @((New-OutputStep 'target-child-new' 'targetChildNewResult'))
                })

            $script:tree.Process() | Should -BeTrue

            [Variables]::GetInstance().HasKey('targetResult') | Should -BeFalse
            [Variables]::GetInstance().Get('targetChildNewResult').Status | Should -Be ([StepStatus]::Skipped)
            [Steps]::GetInstance().Get('target').condition.Expression | Should -Be '$false'
        }

        It 'applies a [StepsTree]-shaped overlay, replacing the target subtree' {
            $script:tree.children[1].Add([StepsTree]::new((New-OutputStep 'target-child-old' 'targetChildOldResult')))

            $script:api.Configuration.RequestOverlay('target', @{
                    type  = 'section'
                    name  = 'Replacement target'
                    slug  = 'target'
                    tags  = @('replaced')
                    items = @((New-OutputStep 'target-child-new' 'targetChildNewResult'))
                })

            $script:tree.Process() | Should -BeTrue

            [PendingOverlays]::GetInstance().HasOverlay('target') | Should -BeFalse
            [Steps]::GetInstance().Exists('target-child-old') | Should -BeFalse
            [Variables]::GetInstance().HasKey('targetChildOldResult') | Should -BeFalse
            [Variables]::GetInstance().Get('targetChildNewResult').success | Should -BeTrue

            $target = $script:tree.children[1]
            $target.GetItem() -is [StepSection] | Should -BeTrue
            $target.GetItem().name | Should -Be 'Replacement target'
            $target.GetItem().tags.HasTag('replaced') | Should -BeTrue
            $target.Count() | Should -Be 1
            $target.children[0].slug | Should -Be 'target-child-new'
        }

        It 'replaces a step''s tags with the overlay''s own when overlaying a step onto a step' {
            # Tags live on the registered item, so a step overlay brings its own (GitHub #29 tracks
            # an option to keep the original tags instead).
            $script:tree.children[1].GetItem().tags.AddTags(@('original'))

            $script:api.Configuration.RequestOverlay('target', ((New-OutputStep 'target' 'replacedResult') + @{ tags = @('overlay') }))

            $script:tree.Process() | Should -BeTrue

            $target = [Steps]::GetInstance().Get('target')
            $target.tags.HasTag('overlay') | Should -BeTrue
            $target.tags.HasTag('original') | Should -BeFalse
        }

        It 'replaces a section and its children when overlaying a step onto a section' {
            $script:tree.Add([StepsTree]::new(@{
                        type  = 'section'
                        name  = 'Section target'
                        slug  = 'section-target'
                        items = @((New-OutputStep 'section-child' 'sectionChildResult'))
                    }))

            $script:api.Configuration.RequestOverlay('section-target', (New-OutputStep 'section-target' 'stepOverSectionResult'))

            $script:tree.Process() | Should -BeTrue

            [PendingOverlays]::GetInstance().HasOverlay('section-target') | Should -BeFalse
            [Steps]::GetInstance().Get('section-target') -is [StepItem] | Should -BeTrue
            [Steps]::GetInstance().Exists('section-child') | Should -BeFalse
            [Variables]::GetInstance().HasKey('sectionChildResult') | Should -BeFalse
            [Variables]::GetInstance().Get('stepOverSectionResult').success | Should -BeTrue
            $script:tree.children[2].Count() | Should -Be 0
        }

        It 'applies a [StepsTree]-shaped overlay that reuses one of the old subtree''s own child slugs' {
            # This is the common overlay case: keep a child's slug, just change its config.
            # Building the overlay eagerly (before the old subtree is unregistered) would
            # collide with the still-registered 'target-child' slug; construction is deferred
            # until after Remove() clears it (see StepsTree.ApplyPendingOverlay()).
            $script:tree.children[1].Add([StepsTree]::new((New-OutputStep 'target-child' 'targetChildOldResult')))

            $script:api.Configuration.RequestOverlay('target', @{
                    type  = 'section'
                    name  = 'Replacement target'
                    slug  = 'target'
                    items = @((New-OutputStep 'target-child' 'targetChildNewResult'))
                })

            $script:tree.Process() | Should -BeTrue

            [Steps]::GetInstance().Exists('target-child') | Should -BeTrue
            [Variables]::GetInstance().HasKey('targetChildOldResult') | Should -BeFalse
            [Variables]::GetInstance().Get('targetChildNewResult').success | Should -BeTrue
        }
    }
}
