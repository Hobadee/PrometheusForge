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

Describe 'StepBase results' {
    BeforeEach {
        [Variables]::Reset()
    }

    It 'is not processed and has no result before SetResult()' {
        $item = [StepBase]::new(@{ slug = 'root' })

        $item.IsProcessed() | Should -BeFalse
        $item.GetResult() | Should -BeNullOrEmpty
    }

    It 'is processed and returns its result after SetResult()' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.SetResult(@{ success = $true })

        $item.IsProcessed() | Should -BeTrue
        $item.GetResult().success | Should -BeTrue
    }

    It 'registers the result as a variable when config.result is set' {
        $item = [StepBase]::new(@{ slug = 'root'; result = 'rootResult' })
        $item.SetResult(@{ success = $true })

        [Variables]::GetInstance().Get('rootResult').success | Should -BeTrue
    }

    It 'does not register a variable when config.result is not set' {
        $item = [StepBase]::new(@{ slug = 'root' })
        $item.SetResult(@{ success = $true })

        [Variables]::GetInstance().HasKey('result') | Should -BeFalse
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
}
