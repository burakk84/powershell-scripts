# 📊 Storage Space Analyzer (PowerShell)

A lightweight, interactive PowerShell utility designed for System Administrators to quickly identify the top 10 largest files on local drives or network shares without installing third-party GUI tools.

## ✨ Features

* **Local & Network Support:** Scan any local drive (`C:\`, `D:\`) or UNC network share (`\\Server\Share`).
* **Instant Top 10 Overview:** Displays the largest files cleanly in the console with exact sizes in both **MB** and **GB**.
* **One-Click CSV Export:** Option to export scan results to a timestamped, Excel-ready `.csv` file under `C:\Temp` (automatically creates the directory if missing).
* **Continuous Workflow:** Runs in an interactive loop, allowing consecutive scans across multiple paths without restarting the script.
* **Zero Dependencies:** Built with pure native PowerShell—no external modules required.

## 🚀 Usage

1. Clone this repository or download `StorageSpaceAnalyzer.ps1`.
2. Open **PowerShell** (Run as Administrator is recommended to avoid access denied errors on system directories).
3. Execute the script:
   ```powershell
   .\StorageSpaceAnalyzer.ps1
   ```
4. Enter the target path when prompted (e.g., `D:\` or `\\FileServer\Public`) and press **Enter**.
5. Choose `Y` or `N` to export the findings to `C:\Temp\LargeFilesReport_YYYYMMDD_HHMMSS.csv`.
6. Enter a new path to scan again, or press `Q` to quit.

## 📋 Requirements

* Windows PowerShell 5.1 or PowerShell 7+
* Read permissions on the target directory or network share

## 🤝 Contributing

Feel free to fork this repository, open issues, or submit pull requests if you have ideas for improvements (such as custom top-N limits or minimum file size filters).

## 📄 License

This project is licensed under the MIT License.
