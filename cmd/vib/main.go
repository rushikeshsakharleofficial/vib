package main

import (
	"bufio"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

const (
	version        = "1.0.0"
	defaultBackupDir = "vib_backup"
	mainConfigFile = "/etc/vib/vib.conf"
)

type Config struct {
	BackupDir    string
	Editor       string
	ShowVersion  bool
	ShowHelp     bool
	NoEdit       bool
	ListBackups  bool
}

func main() {
	cfg := parseFlags()

	if cfg.ShowVersion {
		fmt.Printf("vib version %s\n", version)
		os.Exit(0)
	}

	if cfg.ShowHelp || len(flag.Args()) == 0 {
		showUsage()
		os.Exit(0)
	}

	files := flag.Args()

	// List backups mode
	if cfg.ListBackups {
		for _, file := range files {
			listBackups(file, cfg)
		}
		os.Exit(0)
	}

	// Backup all files
	for _, file := range files {
		if err := backupFile(file, cfg); err != nil {
			fmt.Fprintf(os.Stderr, "Error backing up %s: %v\n", file, err)
		}
	}

	// Open first file in editor (unless --no-edit)
	if !cfg.NoEdit && len(files) > 0 {
		if err := openEditor(files[0], cfg); err != nil {
			fmt.Fprintf(os.Stderr, "Error opening editor: %v\n", err)
			os.Exit(1)
		}
	}
}

func parseFlags() *Config {
	fileConfig := loadConfigFile()

	cfg := &Config{
		BackupDir: getConfigDefault(fileConfig, "BACKUP_DIR", ""),
		Editor:    getConfigDefault(fileConfig, "EDITOR", ""),
	}

	// Check environment variables
	if envDir := os.Getenv("VIB_BACKUP_DIR"); envDir != "" {
		cfg.BackupDir = envDir
	}
	if envEditor := os.Getenv("EDITOR"); envEditor != "" && cfg.Editor == "" {
		cfg.Editor = envEditor
	}

	flag.StringVar(&cfg.BackupDir, "backup-dir", cfg.BackupDir, "Custom backup directory (default: <filedir>/vib_backup)")
	flag.StringVar(&cfg.Editor, "editor", cfg.Editor, "Editor to use (default: vim or nano)")
	flag.BoolVar(&cfg.NoEdit, "no-edit", false, "Only backup, don't open editor")
	flag.BoolVar(&cfg.ListBackups, "list", false, "List backups for specified files")
	flag.BoolVar(&cfg.ShowVersion, "version", false, "Show version")
	flag.BoolVar(&cfg.ShowHelp, "h", false, "Show help")

	flag.Usage = showUsage
	flag.Parse()

	return cfg
}

func loadConfigFile() map[string]string {
	config := make(map[string]string)

	file, err := os.Open(mainConfigFile)
	if err != nil {
		return config
	}
	defer file.Close()

	scanner := bufio.NewScanner(file)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		if idx := strings.Index(line, "="); idx > 0 {
			key := strings.TrimSpace(line[:idx])
			value := strings.TrimSpace(line[idx+1:])
			value = strings.Trim(value, "\"'")
			config[key] = value
		}
	}
	return config
}

func getConfigDefault(config map[string]string, key, defaultVal string) string {
	if val, ok := config[key]; ok && val != "" {
		return val
	}
	return defaultVal
}

func showUsage() {
	fmt.Println("Usage: vib [OPTIONS] <file> [file2 ...]")
	fmt.Println()
	fmt.Println("Backup files before editing with vim/nano.")
	fmt.Println()
	fmt.Println("Options:")
	fmt.Println("  --backup-dir <path>  Custom backup directory")
	fmt.Println("  --editor <name>      Editor to use (vim, nano, etc.)")
	fmt.Println("  --no-edit            Only backup, don't open editor")
	fmt.Println("  --list               List backups for specified files")
	fmt.Println("  --version            Show version")
	fmt.Println("  -h                   Show this help")
	fmt.Println()
	fmt.Println("Environment Variables:")
	fmt.Println("  VIB_BACKUP_DIR       Default backup directory")
	fmt.Println("  EDITOR               Default editor")
	fmt.Println()
	fmt.Println("Configuration File:")
	fmt.Println("  /etc/vib/vib.conf")
	fmt.Println()
	fmt.Println("Backup Structure:")
	fmt.Println("  <backup_dir>/<date>/<filename>.<timestamp>")
	fmt.Println()
	fmt.Println("Examples:")
	fmt.Println("  vib /etc/nginx/nginx.conf")
	fmt.Println("  vib --backup-dir /backup /etc/hosts")
	fmt.Println("  vib --no-edit file1.txt file2.txt")
	fmt.Println("  vib --list /etc/nginx/nginx.conf")
	fmt.Println("  VIB_BACKUP_DIR=/backup vib /etc/hosts")
}

func backupFile(filePath string, cfg *Config) error {
	// Check if file exists
	info, err := os.Stat(filePath)
	if os.IsNotExist(err) {
		fmt.Printf("File %s does not exist. Will create new file.\n", filePath)
		return nil
	}
	if err != nil {
		return err
	}

	// Check if it's a regular file
	if !info.Mode().IsRegular() {
		return fmt.Errorf("%s is not a regular file, skipping backup", filePath)
	}

	// Get absolute path
	absPath, err := filepath.Abs(filePath)
	if err != nil {
		return err
	}

	dirName := filepath.Dir(absPath)
	baseName := filepath.Base(absPath)

	// Determine backup directory
	var backupRoot string
	if cfg.BackupDir != "" {
		backupRoot = cfg.BackupDir
	} else {
		backupRoot = filepath.Join(dirName, defaultBackupDir)
	}

	// Create date-based subdirectory
	dateStr := time.Now().Format("2006-01-02")
	backupDir := filepath.Join(backupRoot, dateStr)

	if err := os.MkdirAll(backupDir, 0755); err != nil {
		return fmt.Errorf("failed to create backup directory: %v", err)
	}

	// Create timestamp for backup filename
	timestamp := time.Now().Format("2006-01-02~15:04:05")
	backupPath := filepath.Join(backupDir, fmt.Sprintf("%s.%s", baseName, timestamp))

	// Copy file preserving permissions
	if err := copyFile(absPath, backupPath, info); err != nil {
		return err
	}

	fmt.Printf("'%s' -> '%s'\n", absPath, backupPath)
	return nil
}

func copyFile(src, dst string, info os.FileInfo) error {
	// Open source file
	srcFile, err := os.Open(src)
	if err != nil {
		return err
	}
	defer srcFile.Close()

	// Create destination file with same permissions
	dstFile, err := os.OpenFile(dst, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, info.Mode())
	if err != nil {
		return err
	}
	defer dstFile.Close()

	// Copy content
	if _, err := io.Copy(dstFile, srcFile); err != nil {
		return err
	}

	// Preserve ownership
	if stat, ok := info.Sys().(*syscall.Stat_t); ok {
		os.Chown(dst, int(stat.Uid), int(stat.Gid))
	}

	// Preserve modification time
	os.Chtimes(dst, time.Now(), info.ModTime())

	return nil
}

func openEditor(filePath string, cfg *Config) error {
	editor := cfg.Editor

	// Auto-detect editor if not specified
	if editor == "" {
		if _, err := exec.LookPath("vim"); err == nil {
			editor = "vim"
		} else if _, err := exec.LookPath("nano"); err == nil {
			editor = "nano"
		} else if _, err := exec.LookPath("vi"); err == nil {
			editor = "vi"
		} else {
			return fmt.Errorf("neither vim nor nano is installed")
		}
	}

	cmd := exec.Command(editor, filePath)
	cmd.Stdin = os.Stdin
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr

	return cmd.Run()
}

func listBackups(filePath string, cfg *Config) {
	absPath, err := filepath.Abs(filePath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		return
	}

	dirName := filepath.Dir(absPath)
	baseName := filepath.Base(absPath)

	var backupRoot string
	if cfg.BackupDir != "" {
		backupRoot = cfg.BackupDir
	} else {
		backupRoot = filepath.Join(dirName, defaultBackupDir)
	}

	fmt.Printf("Backups for: %s\n", absPath)
	fmt.Printf("Backup dir:  %s\n", backupRoot)
	fmt.Println(strings.Repeat("-", 60))

	// Walk backup directory
	found := false
	filepath.Walk(backupRoot, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return nil
		}
		if !info.IsDir() && strings.HasPrefix(info.Name(), baseName+".") {
			found = true
			fmt.Printf("  %s (%s)\n", path, formatSize(info.Size()))
		}
		return nil
	})

	if !found {
		fmt.Println("  No backups found.")
	}
}

func formatSize(bytes int64) string {
	const (
		KB = 1024
		MB = 1024 * KB
		GB = 1024 * MB
	)

	switch {
	case bytes >= GB:
		return fmt.Sprintf("%.2f GB", float64(bytes)/float64(GB))
	case bytes >= MB:
		return fmt.Sprintf("%.2f MB", float64(bytes)/float64(MB))
	case bytes >= KB:
		return fmt.Sprintf("%.2f KB", float64(bytes)/float64(KB))
	default:
		return fmt.Sprintf("%d B", bytes)
	}
}
