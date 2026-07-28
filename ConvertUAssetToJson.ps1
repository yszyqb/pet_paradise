$UE_VERSION = "VER_UE4_24"
$UASSETGUI_EXE = "C:\Program Files (x86)\UAssetGUI.exe"
$PROJECT_ROOT = $PSScriptRoot
$OUTPUT_ROOT = Join-Path $PROJECT_ROOT "_JsonOutput"
$POLL_INTERVAL = 2  # 每2秒检查一次

# 检查 UAssetGUI 是否存在
if (-not (Test-Path $UASSETGUI_EXE)) {
    Write-Host "Error: UAssetGUI.exe not found" -ForegroundColor Red
    Write-Host $UASSETGUI_EXE -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit 1
}

# 转换单个文件的函数
function Convert-UAsset($file) {
    $relativePath = $file.DirectoryName.Substring($PROJECT_ROOT.Length).TrimStart('\')
    $destDir = Join-Path $OUTPUT_ROOT $relativePath
    $destFile = Join-Path $destDir ($file.BaseName + ".json")
    
    # 确保目标目录存在
    if (-not (Test-Path $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }
    
    $timeStamp = Get-Date -Format 'HH:mm:ss'
    Write-Host "[$timeStamp] Converting: $($file.Name)" -ForegroundColor White
    Write-Host "       Source: $($file.FullName)" -ForegroundColor Gray
    Write-Host "       Target: $destFile" -ForegroundColor Gray
    
    $process = Start-Process -FilePath $UASSETGUI_EXE -ArgumentList "tojson", "`"$($file.FullName)`"", "`"$destFile`"", $UE_VERSION -NoNewWindow -Wait -PassThru
    
    if ($process.ExitCode -eq 0) {
        Write-Host "       Status: Success" -ForegroundColor Green
    } else {
        Write-Host "       Status: Failed (Exit: $($process.ExitCode))" -ForegroundColor Red
    }
    Write-Host ""
}

# 一次性增量转换
function Invoke-FullConversion {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "Converting .uasset to JSON (Incremental Mode)" -ForegroundColor Cyan
    Write-Host "Project: $PROJECT_ROOT" -ForegroundColor Green
    Write-Host "Output: $OUTPUT_ROOT" -ForegroundColor Green
    Write-Host "Engine: $UE_VERSION" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
    
    if (-not (Test-Path $OUTPUT_ROOT)) {
        New-Item -ItemType Directory -Path $OUTPUT_ROOT -Force | Out-Null
    }
    
    $uassetFiles = Get-ChildItem -Path $PROJECT_ROOT -Recurse -Filter "*.uasset" | Where-Object {
        $_.FullName -notlike "*_JsonOutput*" -and $_.FullName -notlike "*UAssetGUI*"
    }
    
    $TOTAL = 0
    $SUCCESS = 0
    $FAILED = 0
    $SKIPPED = 0
    
    foreach ($file in $uassetFiles) {
        $TOTAL++
        $relativePath = $file.DirectoryName.Substring($PROJECT_ROOT.Length).TrimStart('\')
        $destDir = Join-Path $OUTPUT_ROOT $relativePath
        $destFile = Join-Path $destDir ($file.BaseName + ".json")
        
        if (-not (Test-Path $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        
        # 增量检测
        $needsConversion = $true
        if (Test-Path $destFile) {
            $uassetTime = $file.LastWriteTime
            $jsonTime = (Get-Item $destFile).LastWriteTime
            
            if ($uassetTime -le $jsonTime) {
                Write-Host "[$TOTAL] Skipping: $($file.Name)" -ForegroundColor Gray
                Write-Host "       Reason: No changes detected" -ForegroundColor Gray
                $SKIPPED++
                $needsConversion = $false
            }
        }
        
        if ($needsConversion) {
            Write-Host "[$TOTAL] Converting: $($file.Name)" -ForegroundColor White
            Write-Host "       Source: $($file.FullName)" -ForegroundColor Gray
            Write-Host "       Target: $destFile" -ForegroundColor Gray
            
            $process = Start-Process -FilePath $UASSETGUI_EXE -ArgumentList "tojson", "`"$($file.FullName)`"", "`"$destFile`"", $UE_VERSION -NoNewWindow -Wait -PassThru
            
            if ($process.ExitCode -eq 0) {
                $SUCCESS++
                Write-Host "       Status: Success" -ForegroundColor Green
            } else {
                $FAILED++
                Write-Host "       Status: Failed (Exit: $($process.ExitCode))" -ForegroundColor Red
            }
        }
        Write-Host ""
    }
    
    # ==================== 清理已删除蓝图对应的JSON文件 ====================
    Write-Host ""
    Write-Host "--- Cleaning up stale JSON files (orphaned uasset deleted) ---" -ForegroundColor Yellow
    
    $DELETED = 0
    # 收集源项目中所有 .uasset 文件的相对路径（用于快速查找）
    $uassetRelPaths = @{}
    foreach ($file in $uassetFiles) {
        $rel = $file.DirectoryName.Substring($PROJECT_ROOT.Length).TrimStart('\')
        $uassetRelPaths["$rel/$($file.BaseName)"] = $true
    }
    
    # 遍历 _JsonOutput 中所有 JSON 文件
    $jsonFiles = Get-ChildItem -Path $OUTPUT_ROOT -Recurse -Filter "*.json"
    foreach ($jsonFile in $jsonFiles) {
        $jsonRelDir = $jsonFile.DirectoryName.Substring($OUTPUT_ROOT.Length).TrimStart('\')
        $jsonKey = "$jsonRelDir/$($jsonFile.BaseName)"
        
        # 如果对应的 .uasset 不存在于源项目中，则删除该 JSON
        if (-not $uassetRelPaths.ContainsKey($jsonKey)) {
            Remove-Item -Path $jsonFile.FullName -Force
            $timeStamp = Get-Date -Format 'HH:mm:ss'
            Write-Host "[$timeStamp] Deleted stale JSON: $($jsonFile.FullName)" -ForegroundColor DarkYellow
            $DELETED++
        }
    }
    
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "Conversion Complete" -ForegroundColor Cyan
    Write-Host "Total: $TOTAL  Converted: $SUCCESS  Skipped: $SKIPPED  Failed: $FAILED  Cleaned: $DELETED" -ForegroundColor White
    Write-Host "Output: $OUTPUT_ROOT" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
}

# 轮询监听模式
function Invoke-WatchMode {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "Auto Watch Mode - Monitoring .uasset changes" -ForegroundColor Cyan
    Write-Host "Project: $PROJECT_ROOT" -ForegroundColor Green
    Write-Host "Output: $OUTPUT_ROOT" -ForegroundColor Green
    Write-Host "Engine: $UE_VERSION" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "Press Ctrl+C to stop monitoring" -ForegroundColor Yellow
    Write-Host ""
    
    if (-not (Test-Path $OUTPUT_ROOT)) {
        New-Item -ItemType Directory -Path $OUTPUT_ROOT -Force | Out-Null
    }
    
    # 记录初始状态（文件路径 -> 最后修改时间）
    $fileState = @{}
    Get-ChildItem -Path $PROJECT_ROOT -Recurse -Filter "*.uasset" | Where-Object {
        $_.FullName -notlike "*_JsonOutput*" -and $_.FullName -notlike "*UAssetGUI*"
    } | ForEach-Object {
        $fileState[$_.FullName] = $_.LastWriteTime
    }
    
    Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Started watching, monitoring $($fileState.Count) files..." -ForegroundColor Yellow
    Write-Host ""
    
    # 轮询循环
    while ($true) {
        Start-Sleep -Seconds $POLL_INTERVAL
        
        # 获取当前所有文件
        $currentFiles = Get-ChildItem -Path $PROJECT_ROOT -Recurse -Filter "*.uasset" | Where-Object {
            $_.FullName -notlike "*_JsonOutput*" -and $_.FullName -notlike "*UAssetGUI*"
        }
        
        # 获取当前文件路径集合
        $currentFilePaths = $currentFiles | Select-Object -ExpandProperty FullName
        
        # 检查新增和修改的文件
        foreach ($file in $currentFiles) {
            $filePath = $file.FullName
            $lastWriteTime = $file.LastWriteTime
            
            # 检查是否是新文件
            if (-not $fileState.ContainsKey($filePath)) {
                $timeStamp = Get-Date -Format 'HH:mm:ss'
                Write-Host "[$timeStamp] New file detected: $($file.Name)" -ForegroundColor Magenta
                Convert-UAsset $file
                $fileState[$filePath] = $lastWriteTime
            }
            # 检查是否被修改
            elseif ($fileState[$filePath] -ne $lastWriteTime) {
                $timeStamp = Get-Date -Format 'HH:mm:ss'
                Write-Host "[$timeStamp] Modified file detected: $($file.Name)" -ForegroundColor Cyan
                Convert-UAsset $file
                $fileState[$filePath] = $lastWriteTime
            }
        }
        
        # 检查删除的文件（先复制键数组，避免枚举时修改集合）
        $existingPaths = @($fileState.Keys)
        foreach ($existingPath in $existingPaths) {
            if ($existingPath -notin $currentFilePaths) {
                $timeStamp = Get-Date -Format 'HH:mm:ss'
                Write-Host "[$timeStamp] Deleted file detected: $($existingPath | Split-Path -Leaf)" -ForegroundColor Red
                
                # 同步删除对应的 JSON 文件
                $relativePath = $existingPath.Substring($PROJECT_ROOT.Length).TrimStart('\')
                $jsonFile = Join-Path $OUTPUT_ROOT ($relativePath -replace '\.uasset$', '.json')
                
                if (Test-Path $jsonFile) {
                    Remove-Item -Path $jsonFile -Force
                    Write-Host "       Deleted corresponding JSON: $($jsonFile | Split-Path -Leaf)" -ForegroundColor DarkRed
                }
                
                # 从状态表中移除
                $fileState.Remove($existingPath)
            }
        }
    }
}

# 显示使用说明并选择模式
Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "UAsset to JSON Converter" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "1) Full Conversion (Incremental) - Convert all changed files" -ForegroundColor White
Write-Host "2) Auto Watch Mode - Auto convert when files change" -ForegroundColor White
Write-Host ""

$choice = Read-Host "Enter your choice (1 or 2)"

if ($choice -eq "2") {
    Invoke-WatchMode
} else {
    Invoke-FullConversion
    Read-Host "Press Enter to exit"
}