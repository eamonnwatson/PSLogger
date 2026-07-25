@{
    RootModule        = 'PSLogger.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = '8f2df20d-ff46-4cf4-a579-828262a45db0'
    Author            = 'Eamonn Watson'
    CompanyName       = ''
    Copyright         = '(c) 2026 Eamonn Watson. All rights reserved.'
    Description       = 'A small PowerShell logging module with configurable console and optional file logging.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    FunctionsToExport = @(
        'Get-LogConfiguration',
        'Set-LogConfiguration',
        'Write-Log',
        'Push-LogScope',
        'Pop-LogScope',
        'Measure-Log'
    )

    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags         = @('logging', 'logger', 'powershell')
            ReleaseNotes = 'Initial PSLogger module.'
        }
    }
}
