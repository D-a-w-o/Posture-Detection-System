@echo off
title GitHub Auto Uploader
cls

echo ========================================================
echo             GITHUB AUTO REPOSITORY UPLOADER
echo ========================================================
echo.

:: Initialize Git if needed
if not exist ".git" (
    git init
)

:: Force branch name to main
git branch -M main

:: Stage all project files
echo Staging project files...
git add .

:: Commit files
git commit -m "Initial Project Upload"

echo.
:: Get repository URL from user
set /p repo_url="Enter your GitHub Repository URL: "

:: Configure remote origin
git remote remove origin >nul 2>&1
git remote add origin %repo_url%

echo.
:: Push files to GitHub
echo Pushing project files to GitHub (main branch)...
git push -u origin main

echo.
echo ========================================================
echo               PROCESS COMPLETED SUCCESSFULLY!
echo ========================================================
pause