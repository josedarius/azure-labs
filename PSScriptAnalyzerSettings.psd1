@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Scripts write results to the pipeline and status to the host on purpose.
        'PSAvoidUsingWriteHost'
    )
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('7.2')
        }
    }
}
