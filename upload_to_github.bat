@echo off
title GitHub Auto Uploader
cls

echo ========================================================
echo             GITHUB AUTO REPOSITORY UPLOADER
echo ========================================================
echo.

:: Step 1: Ensure .gitignore exists
if not exist ".gitignore" (
    echo [.gitignore] file not found. Generating default rules...
    (
        echo __pycache__/
        echo *.pyc
        echo venv/
        echo env/
        echo .env
        echo .vscode/
        echo build/
        echo dist/
        echo *.spec
    ) > .gitignore
    echo [.gitignore] created successfully.
) else (
    echo [.gitignore] already exists. Skipping creation.
)

echo.
:: Step 2: Initialize Git Repository
if not exist ".git" (
    echo Initializing local Git repository...
    git init
    git branch -M main
) else (
    echo Local Git repository already initialized.
)

echo.
:: Step 3: Stage and Commit Files
echo Staging project files...
git add .

set /p commit_msg="Enter commit message (Press Enter for 'Initial Project Upload'): "
if "%commit_msg%"=="" set commit_msg=Initial Project Upload

git commit -m "%commit_msg%"

echo.
:: Step 4: Configure Remote Origin
git remote get-url origin >nul 2>&1
if %errorlevel% neq 0 (
    echo Remote origin not found.
    set /p repo_url="Enter your GitHub Repository URL (e.g., https://github.com/...): "
    git remote add origin %repo_url%
) else (
    echo Remote origin is already configured.
)

echo.
:: Step 5: Push Files to GitHub
echo Pushing project files to GitHub (main branch)...
git push -u origin main

echo.
echo ========================================================
echo               PROCESS COMPLETED SUCCESSFULLY
echo ========================================================
pause