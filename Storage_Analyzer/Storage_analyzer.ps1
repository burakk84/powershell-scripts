# Clear the console screen
Clear-Host

while ($true) {
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host "           STORAGE SPACE ANALYZER v1.0            " -ForegroundColor Yellow
    Write-Host "==================================================" -ForegroundColor Cyan
    
    # Prompt user for target path
    $TargetPath = Read-Host "Enter target path to scan (e.g., C:\ or \\Server\Share) [Press 'Q' to Quit]"

    # Exit condition
    if ($TargetPath -eq 'Q' -or $TargetPath -eq 'q') {
        Write-Host "Exiting Storage Space Analyzer..." -ForegroundColor Gray
        break
    }

    # Validate path existence
    if (-not (Test-Path -Path $TargetPath)) {
        Write-Host "`n[ERROR] Path not found or access denied!`n" -ForegroundColor Red
        continue
    }

    Write-Host "`nScanning '$TargetPath', please wait..." -ForegroundColor Cyan

    # Scan files and retrieve top 10 largest items
    $Results = Get-ChildItem -Path $TargetPath -Recurse -File -ErrorAction SilentlyContinue | 
        Sort-Object Length -Descending | 
        Select-Object -First 10 @{Name="FileName";Expression={$_.Name}}, 
            @{Name="Size_MB";Expression={[math]::Round($_.Length / 1MB, 2)}}, 
            @{Name="Size_GB";Expression={[math]::Round($_.Length / 1GB, 2)}}, 
            @{Name="DirectoryPath";Expression={$_.DirectoryName}}

    # Display results and prompt for CSV export
    if ($Results) {
        $Results | Format-Table -AutoSize

        $ExportChoice = Read-Host "Would you like to export this report to C:\Temp as CSV (Excel)? (Y/N)"
        
        if ($ExportChoice -eq 'Y' -or $ExportChoice -eq 'y') {
            $ExportFolder = "C:\Temp"
            
            # Create C:\Temp directory if it doesn't exist
            if (-not (Test-Path -Path $ExportFolder)) {
                New-Item -ItemType Directory -Path $ExportFolder | Out-Null
            }

            $Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
            $FilePath = "$ExportFolder\LargeFilesReport_$Timestamp.csv"

            # Export to CSV with UTF8 encoding
            $Results | Export-Csv -Path $FilePath -NoTypeInformation -Encoding UTF8
            
            Write-Host "`n[SUCCESS] Report successfully saved to: $FilePath" -ForegroundColor Green
        }
    }
    else {
        Write-Host "`nNo files found in the specified directory.`n" -ForegroundColor Yellow
    }

    Write-Host "`nReady for a new scan..." -ForegroundColor DarkGray
    Start-Sleep -Seconds 2
    Write-Host ""
}
