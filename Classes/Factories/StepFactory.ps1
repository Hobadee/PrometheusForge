class StepFactory {
    <#
    .SYNOPSIS
    Builds the right [StepBase] subclass for a step/section config.

    .DESCRIPTION
    - type: step    -> [StepItem]
    - type: section -> [StepSection]
    - no type       -> [StepSection] (the historical default; logged at Debug)
    - anything else -> throws, so a typo such as 'stpe' is not silently treated as a section
    #>

    static [StepBase] Create([object] $config) {
        <#
        .SYNOPSIS
        Creates a [StepItem] or [StepSection] from config.

        .PARAMETER config
        The raw step or section configuration.

        .OUTPUTS
        [StepBase] The constructed item. Not registered; the caller adds it to [Steps].
        #>
        if ($null -eq $config) {
            throw [System.ArgumentNullException]::new('config', 'config cannot be null')
        }

        $type = $config.type

        if ([string]::IsNullOrEmpty($type)) {
            [Log]::Debug("'$($config.slug)' has no type; treating it as a section.", "[StepFactory]::Create()")
            return [StepSection]::new($config)
        }

        switch ($type) {
            'step' {
                return [StepItem]::new($config)
            }
            'section' {
                return [StepSection]::new($config)
            }
        }

        throw [System.ArgumentException]::new("Unsupported item type '$type' for '$($config.slug)'. Expected 'step' or 'section'.", 'config')
    }

}
