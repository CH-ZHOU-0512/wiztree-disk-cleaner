# WizTree CSV contract

WizTree's official guide defines the base export columns as:

```text
File Name, Size, Allocated, Modified, Attributes, Files, Folders
```

Official semantics:

- Folder names end with `\`.
- Folder `Size` and `Allocated` values include contained files and subfolders; summing folder rows double-counts space.
- File values describe the individual file.
- A leading zero in a non-zero `Allocated` text value marks a hard link that consumes no additional disk space and must not be counted again.
- `Modified` uses `yyyy/MM/dd HH:mm:ss` unless export options change time handling.
- Newer WizTree releases may append optional columns and drive-capacity data. Parse by column name and tolerate extra columns.

For reliable analysis, export both files and folders, do not apply filters, and sort by allocated size when convenient. Example official command-line shape:

```powershell
WizTree64.exe "C:" /export="C:\temp\cdrive.csv" /admin=1 /sortby=2 /exportUTCTime=1
```

Running as administrator enables the fast NTFS MFT scan. The user controls whether to accept an elevation prompt.

Sources:

- https://www.diskanalyzer.com/guide#exporting-wiztree-file-data-to-csv-file
- https://www.diskanalyzer.com/guide#command-line-csv-export
