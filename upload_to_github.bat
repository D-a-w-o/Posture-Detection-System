@echo off
title GitHub Auto Uploader
cls

echo ========================================================
echo             GITHUB AUTO REPOSITORY UPLOADER
echo ========================================================
echo.

:: Ensure main branch
git branch -M main

:: Stage and commit
echo Staging project files...
git add .
git commit -m "Initial Project Upload" >nul 2>&1

echo.
:: Ask for GitHub details
set /p username="Enter your GitHub Username (e.g. D-a-w-o): "
set /p token="Enter your Personal Access Token (starts with ghp_): "

echo.
:: Set authenticated remote URL
git remote remove origin >nul 2>&1
git remote add origin https://%username%:%token%@github.com/%username%/posture-detection-system.git

echo Pushing project files to GitHub (main branch)...
git push -u origin main

echo.
echo ========================================================
echo               PROCESS COMPLETED SUCCESSFULLY!
echo ========================================================
pause