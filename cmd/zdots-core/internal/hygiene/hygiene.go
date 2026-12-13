// Package hygiene implements the zdots-hygiene storage hygiene & eviction applet.
package hygiene

import (
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"github.com/just3ws/zdots/cmd/zdots-core/internal/otel"
	"github.com/just3ws/zdots/cmd/zdots-core/internal/storage"
)

var hex16Re = regexp.MustCompile(`^[0-9a-f]{16}$`)

type scanResult struct {
	ingestBytes        int64
	olderIngestBytes   int64
	olderIngestCount   int
	hfCacheBytes       int64
	devCacheDirs       []string
	devCacheBytes      int64
	browserCacheDirs   []string
	browserCacheBytes  int64
	staleDiagFiles     []string
	staleDiagBytes     int64
	uvCacheBytes       int64
	pipCacheDirs       []string
	pipCacheBytes      int64
	trivyCacheDirs     []string
	trivyCacheBytes    int64
	goCacheDir         string
	goCacheBytes       int64
	codexCacheBytes    int64
	staleNpxDirs       []string
	staleNpxBytes      int64
	staleScratchFiles  []string
	staleScratchBytes  int64
	brewCacheDir       string
	brewCacheBytes     int64
	totalReclaimable   int64
}

// Run executes the zdots-hygiene applet and returns an exit code.
func Run(args []string) int {
	return runWithIO(args, os.Stdout, os.Stderr, true)
}

func runWithIO(args []string, stdout, stderr io.Writer, runStorage bool) int {
	apply := false
	purgeCaches := false
	purgeBrowsers := false
	for _, arg := range args {
		switch arg {
		case "-f", "--apply":
			apply = true
		case "--purge-caches":
			purgeCaches = true
		case "--purge-browsers":
			purgeBrowsers = true
		case "-h", "--help":
			printUsage(stdout)
			return 0
		default:
			fmt.Fprintf(stderr, "zdots-hygiene: unknown option: %s\n", arg)
			return 1
		}
	}

	tracer := otel.New("zdots-hygiene")
	defer tracer.Flush(250 * time.Millisecond)

	root := tracer.Start("hygiene.run", nil)
	root.SetAttr("apply", apply)
	root.SetAttr("purge_caches", purgeCaches)
	root.SetAttr("purge_browsers", purgeBrowsers)

	home, _ := os.UserHomeDir()
	now := time.Now()

	scanSpan := tracer.Start("hygiene.scan", root)
	res := scanHome(home, now, stderr)
	if purgeCaches {
		res.totalReclaimable += res.hfCacheBytes + res.uvCacheBytes + res.devCacheBytes
	}
	if purgeBrowsers {
		res.totalReclaimable += res.browserCacheBytes
	}
	scanSpan.SetAttr("reclaimable_bytes", res.totalReclaimable)
	scanSpan.SetAttr("stale_diag_count", len(res.staleDiagFiles))
	scanSpan.SetAttr("stale_npx_count", len(res.staleNpxDirs))
	scanSpan.SetAttr("stale_scratch_count", len(res.staleScratchFiles))
	scanSpan.End(true, "")

	if !apply {
		npxDir := filepath.Join(home, ".npm", "_npx")
		scratchDir := filepath.Join(home, ".local", "state", "just3ws", "scratch")
		fmt.Fprint(stdout, "zdots-hygiene: dry run -- pass -f or --apply to execute sweeps.\n\n")
		fmt.Fprintln(stdout, "Candidate Evictions:")
		fmt.Fprintf(stdout, "  1. Durable Ingest Sources:         retained; %d files >7d (%s)\n",
			res.olderIngestCount, fmtBytes(res.ingestBytes))
		if purgeCaches {
			fmt.Fprintf(stdout, "  2. HuggingFace Hub Cache:          %-8s  (purge with --purge-caches)\n",
				fmtBytes(res.hfCacheBytes))
		} else {
			fmt.Fprintf(stdout, "  2. HuggingFace Hub Cache:          retained; pass --purge-caches to clear (%s)\n",
				fmtBytes(res.hfCacheBytes))
		}
		fmt.Fprintf(stdout, "  3. Old Logs & Rotations:           %-8s  (diagnostics >14d, archives >30d; %d files)\n",
			fmtBytes(res.staleDiagBytes), len(res.staleDiagFiles))
		if purgeCaches {
			fmt.Fprintf(stdout, "  4. Python uv Cache:              %-8s  (full clean with --purge-caches)\n",
				fmtBytes(res.uvCacheBytes))
		} else {
			fmt.Fprintf(stdout, "  4. Python uv Cache:              %-8s  (prune; pass --purge-caches for full clean)\n",
				fmtBytes(res.uvCacheBytes))
		}
		fmt.Fprintf(stdout, "  5. Python pip Cache:             %-8s\n",
			fmtBytes(res.pipCacheBytes))
		fmt.Fprintf(stdout, "  6. Trivy Vulnerability Cache:      %-8s\n",
			fmtBytes(res.trivyCacheBytes))
		fmt.Fprintf(stdout, "  7. Go Build Cache:                 %-8s\n",
			fmtBytes(res.goCacheBytes))
		fmt.Fprintf(stdout, "  8. Codex Runtimes Cache:           %-8s\n",
			fmtBytes(res.codexCacheBytes))
		fmt.Fprintf(stdout, "  9. Stale npx Runtimes (>30d):      %-8s  (%d dirs in %s)\n",
			fmtBytes(res.staleNpxBytes), len(res.staleNpxDirs), npxDir)
		fmt.Fprintf(stdout, " 10. Stale Audio Scratch (>2d):      %-8s  (%d files in %s)\n",
			fmtBytes(res.staleScratchBytes), len(res.staleScratchFiles), scratchDir)
		fmt.Fprintf(stdout, " 11. Homebrew Download Cache:        %-8s\n",
			fmtBytes(res.brewCacheBytes))
		if purgeCaches {
			fmt.Fprintf(stdout, " 12. Tool & Updater Caches:          %-8s  (%d dirs; --purge-caches)\n",
				fmtBytes(res.devCacheBytes), len(res.devCacheDirs))
		} else {
			fmt.Fprintf(stdout, " 12. Tool & Updater Caches:          retained; pass --purge-caches to clear (%s)\n",
				fmtBytes(res.devCacheBytes))
		}
		if purgeBrowsers {
			fmt.Fprintf(stdout, " 13. Browser Caches:                 %-8s  (%d dirs; --purge-browsers)\n",
				fmtBytes(res.browserCacheBytes), len(res.browserCacheDirs))
		} else {
			fmt.Fprintf(stdout, " 13. Browser Caches:                 retained; pass --purge-browsers to clear (%s)\n",
				fmtBytes(res.browserCacheBytes))
		}
		fmt.Fprintln(stdout, "  ─────────────────────────────────────────────────────────────")
		fmt.Fprintf(stdout, "  Total Estimated Reclaimable:      %-8s  (excludes uv/Docker/pnpm estimates)\n\n",
			fmtBytes(res.totalReclaimable))
		fmt.Fprint(stdout, "To execute, run:\n  zdots-hygiene -f\n")
		root.End(true, "")
		return 0
	}

	applySpan := tracer.Start("hygiene.apply", root)
	executeSweeps(home, res, purgeCaches, purgeBrowsers, stdout, stderr)
	applySpan.End(true, "")

	if runStorage {
		fmt.Fprint(stdout, "\nzdots-hygiene: sweep complete. Current status:\n")
		_ = storage.Run(nil)
	}

	root.End(true, "")
	return 0
}

func printUsage(w io.Writer) {
	fmt.Fprint(w, `zdots-hygiene — Unified system storage hygiene & eviction routine

Usage:
  zdots-hygiene [options]

Options:
  (no flag)         Dry run mode — preview reclaimable space and actions
  -f, --apply       Execute non-destructive cleanup sweeps
  --purge-caches    Also purge regenerable ~/.cache, updater, and HuggingFace caches (requires -f)
  --purge-browsers  Also purge Chrome/Firefox/Chromium caches (requires -f)
  -h, --help        Show this help message

Actions Executed on --apply:
  1. Docker/Colima VM: Prune unused images/volumes & run fstrim inside Colima
  2. Python Caches: Prune dangling uv entries & purge pip cache
  3. Security/Build Caches: Purge Trivy DB cache & Go build cache
  4. Homebrew: Remove old formula bottles & clear brew download cache
  5. Ingestion & Model Caches: Retained; never age-pruned (ingest-sources, huggingface)
  6. Diagnostic Logs: Remove stale trace dumps (>14d) & rotated archives (>30d)
  7. Agent Runtimes: Purge obsolete codex-runtimes cache
  8. Package Caches: Prune unreferenced pnpm packages, stale npx (>30d), and unused mise versions
`)
}

func scanHome(home string, now time.Time, stderr io.Writer) scanResult {
	var res scanResult

	ingestDir := filepath.Join(home, ".local", "state", "zdots", "ingest-sources")
	res.ingestBytes = dirBytes(ingestDir)
	_ = filepath.WalkDir(ingestDir, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return nil
		}
		if info, infoErr := d.Info(); infoErr == nil && olderThanDays(now, info.ModTime(), 7) {
			res.olderIngestBytes += info.Size()
			res.olderIngestCount++
		}
		return nil
	})

	logStateDir := filepath.Join(home, ".local", "state", "zsh")
	if entries, err := os.ReadDir(logStateDir); err == nil {
		for _, e := range entries {
			if e.IsDir() {
				continue
			}
			name := e.Name()
			info, infoErr := e.Info()
			if infoErr != nil {
				continue
			}
			isDiag := strings.HasPrefix(name, "collector-diag-") && strings.HasSuffix(name, ".jsonl") && olderThanDays(now, info.ModTime(), 14)
			isArchive := strings.Contains(name, ".log.") && strings.HasSuffix(name, ".gz") && olderThanDays(now, info.ModTime(), 30)
			if isDiag || isArchive {
				res.staleDiagFiles = append(res.staleDiagFiles, filepath.Join(logStateDir, name))
				res.staleDiagBytes += info.Size()
			}
		}
	}

	res.hfCacheBytes = dirBytes(filepath.Join(home, ".cache", "huggingface"))

	for _, candidate := range []string{
		filepath.Join(home, ".cache", "act"),
		filepath.Join(home, ".cache", "actcache"),
		filepath.Join(home, ".cache", "chrome-devtools-mcp"),
		filepath.Join(home, ".cache", "node"),
		filepath.Join(home, ".cache", "selenium"),
		filepath.Join(home, ".cache", "torch"),
		filepath.Join(home, "Library", "Caches", "ms-playwright"),
		filepath.Join(home, "Library", "Caches", "antigravity-updater"),
		filepath.Join(home, "Library", "Caches", "claude-devtools-updater"),
	} {
		if sz := dirBytes(candidate); sz > 0 {
			res.devCacheDirs = append(res.devCacheDirs, candidate)
			res.devCacheBytes += sz
		}
	}

	for _, candidate := range []string{
		filepath.Join(home, "Library", "Caches", "Google", "Chrome"),
		filepath.Join(home, "Library", "Caches", "Google", "Chrome-headless"),
		filepath.Join(home, "Library", "Caches", "Google", "Chrome for Testing"),
		filepath.Join(home, "Library", "Caches", "Firefox"),
		filepath.Join(home, "Library", "Caches", "Chromium"),
	} {
		if sz := dirBytes(candidate); sz > 0 {
			res.browserCacheDirs = append(res.browserCacheDirs, candidate)
			res.browserCacheBytes += sz
		}
	}

	res.uvCacheBytes = dirBytes(filepath.Join(home, ".cache", "uv"))
	for _, candidate := range []string{
		filepath.Join(home, ".cache", "pip"),
		filepath.Join(home, "Library", "Caches", "pip"),
	} {
		if sz := dirBytes(candidate); sz > 0 {
			res.pipCacheDirs = append(res.pipCacheDirs, candidate)
			res.pipCacheBytes += sz
		}
	}
	for _, candidate := range []string{
		filepath.Join(home, ".cache", "trivy"),
		filepath.Join(home, "Library", "Caches", "trivy"),
	} {
		if sz := dirBytes(candidate); sz > 0 {
			res.trivyCacheDirs = append(res.trivyCacheDirs, candidate)
			res.trivyCacheBytes += sz
		}
	}
	if _, err := exec.LookPath("go"); err == nil {
		if out, err := exec.Command("go", "env", "GOCACHE").Output(); err == nil {
			gcache := strings.TrimSpace(string(out))
			if gcache != "" {
				res.goCacheDir = gcache
				res.goCacheBytes = dirBytes(gcache)
			}
		}
	}
	res.codexCacheBytes = dirBytes(filepath.Join(home, ".cache", "codex-runtimes"))

	npxDir := filepath.Join(home, ".npm", "_npx")
	if entries, err := os.ReadDir(npxDir); err == nil {
		for _, e := range entries {
			if !e.IsDir() {
				continue
			}
			full := filepath.Join(npxDir, e.Name())
			info, infoErr := e.Info()
			if infoErr != nil || !olderThanDays(now, info.ModTime(), 30) {
				continue
			}
			if isValidNpxSignature(full) {
				res.staleNpxDirs = append(res.staleNpxDirs, full)
				res.staleNpxBytes += dirBytes(full)
			} else {
				fmt.Fprintf(stderr, "zdots-hygiene: [warn] skipping anomalous npx path (signature mismatch): %s\n", full)
			}
		}
	}

	scratchDir := filepath.Join(home, ".local", "state", "just3ws", "scratch")
	_ = filepath.WalkDir(scratchDir, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return nil
		}
		ext := strings.ToLower(filepath.Ext(d.Name()))
		if ext != ".wav" && ext != ".mp3" && ext != ".flac" {
			return nil
		}
		if info, infoErr := d.Info(); infoErr == nil && olderThanDays(now, info.ModTime(), 2) {
			res.staleScratchFiles = append(res.staleScratchFiles, path)
			res.staleScratchBytes += info.Size()
		}
		return nil
	})

	if _, err := exec.LookPath("brew"); err == nil {
		if out, err := exec.Command("brew", "--cache").Output(); err == nil {
			bcache := strings.TrimSpace(string(out))
			if bcache != "" {
				res.brewCacheDir = bcache
				res.brewCacheBytes = dirBytes(bcache)
			}
		}
	}

	res.totalReclaimable = res.staleDiagBytes + res.pipCacheBytes + res.trivyCacheBytes + res.goCacheBytes + res.codexCacheBytes + res.staleNpxBytes + res.staleScratchBytes + res.brewCacheBytes
	return res
}

func executeSweeps(home string, res scanResult, purgeCaches, purgeBrowsers bool, stdout, stderr io.Writer) {
	fmt.Fprintln(stdout, "zdots-hygiene: executing storage hygiene sweeps...")

	fmt.Fprintf(stdout, "  [hygiene] preserving durable ingest sources; no age-based deletion (%s)\n",
		fmtBytes(res.ingestBytes))

	if len(res.staleDiagFiles) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging %d stale diagnostic dumps (>14d) and rotated log archives (>30d)...\n", len(res.staleDiagFiles))
		for _, f := range res.staleDiagFiles {
			_ = os.Remove(f)
		}
		fmt.Fprintf(stdout, "  [hygiene] freed %s from stale logs\n", fmtBytes(res.staleDiagBytes))
	} else {
		fmt.Fprintln(stdout, "  [hygiene] diagnostic dumps & log archives clean")
	}

	if _, err := exec.LookPath("docker-reclaim"); err == nil {
		fmt.Fprintln(stdout, "  [hygiene] running docker-reclaim -f...")
		if err := exec.Command("docker-reclaim", "-f").Run(); err != nil {
			fmt.Fprintf(stderr, "  [hygiene:warn] docker-reclaim -f failed: %v\n", err)
		}
	}

	if _, err := exec.LookPath("uv"); err == nil {
		if purgeCaches {
			fmt.Fprintf(stdout, "  [hygiene] cleaning entire uv cache (%s)...\n", fmtBytes(res.uvCacheBytes))
			if err := exec.Command("uv", "cache", "clean").Run(); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] uv cache clean failed: %v\n", err)
			}
		} else {
			fmt.Fprintln(stdout, "  [hygiene] pruning dangling uv cache entries...")
			if err := exec.Command("uv", "cache", "prune").Run(); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] uv cache prune failed: %v\n", err)
			}
		}
	}

	if purgeCaches && res.hfCacheBytes > 0 {
		hfDir := filepath.Join(home, ".cache", "huggingface")
		fmt.Fprintf(stdout, "  [hygiene] purging HuggingFace Hub cache (%s)...\n", fmtBytes(res.hfCacheBytes))
		if err := os.RemoveAll(hfDir); err != nil {
			fmt.Fprintf(stderr, "  [hygiene:warn] failed to remove HuggingFace cache %s: %v\n", hfDir, err)
		}
	}

	if purgeCaches && len(res.devCacheDirs) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging %d tool/updater cache dirs (%s)...\n", len(res.devCacheDirs), fmtBytes(res.devCacheBytes))
		for _, d := range res.devCacheDirs {
			if err := os.RemoveAll(d); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] failed to remove cache %s: %v\n", d, err)
			}
		}
	}

	if purgeBrowsers && len(res.browserCacheDirs) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging %d browser cache dirs (%s)...\n", len(res.browserCacheDirs), fmtBytes(res.browserCacheBytes))
		for _, d := range res.browserCacheDirs {
			if err := os.RemoveAll(d); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] failed to remove browser cache %s: %v\n", d, err)
			}
		}
	}

	if len(res.pipCacheDirs) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging pip cache (%s)...\n", fmtBytes(res.pipCacheBytes))
		for _, d := range res.pipCacheDirs {
			if err := os.RemoveAll(d); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] failed to remove pip cache %s: %v\n", d, err)
			}
		}
	}

	if len(res.trivyCacheDirs) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging trivy cache (%s)...\n", fmtBytes(res.trivyCacheBytes))
		for _, d := range res.trivyCacheDirs {
			if err := os.RemoveAll(d); err != nil {
				fmt.Fprintf(stderr, "  [hygiene:warn] failed to remove trivy cache %s: %v\n", d, err)
			}
		}
	}

	if res.goCacheDir != "" && res.goCacheBytes > 0 {
		fmt.Fprintf(stdout, "  [hygiene] cleaning Go build cache (%s)...\n", fmtBytes(res.goCacheBytes))
		if err := exec.Command("go", "clean", "-cache").Run(); err != nil {
			fmt.Fprintf(stderr, "  [hygiene:warn] go clean -cache failed: %v\n", err)
		}
	}

	codexDir := filepath.Join(home, ".cache", "codex-runtimes")
	if fi, err := os.Stat(codexDir); err == nil && fi.IsDir() {
		fmt.Fprintln(stdout, "  [hygiene] removing codex-runtimes cache...")
		_ = os.RemoveAll(codexDir)
	}

	if _, err := exec.LookPath("brew"); err == nil {
		fmt.Fprintln(stdout, "  [hygiene] running brew cleanup...")
		if err := exec.Command("brew", "cleanup", "--prune=all").Run(); err != nil {
			fmt.Fprintf(stderr, "  [hygiene:warn] brew cleanup failed: %v\n", err)
		}
		if res.brewCacheDir != "" {
			_ = os.RemoveAll(res.brewCacheDir)
		}
	}

	if len(res.staleScratchFiles) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging %d stale audio scratch files (>2d)...\n", len(res.staleScratchFiles))
		for _, f := range res.staleScratchFiles {
			_ = os.Remove(f)
		}
		fmt.Fprintf(stdout, "  [hygiene] freed %s from audio scratch buffer\n", fmtBytes(res.staleScratchBytes))
	} else {
		fmt.Fprintln(stdout, "  [hygiene] media audio scratch buffer clean (no files >2d)")
	}

	if _, err := exec.LookPath("pnpm"); err == nil {
		out, err := exec.Command("pnpm", "store", "path").Output()
		pstore := strings.TrimSpace(string(out))
		if err == nil && pstore != "" {
			if fi, stErr := os.Stat(pstore); stErr == nil && fi.IsDir() {
				fmt.Fprintf(stdout, "  [hygiene] pruning unreferenced packages from pnpm store (%s)...\n", pstore)
				_ = exec.Command("pnpm", "store", "prune").Run()
			} else {
				fmt.Fprintln(stderr, "  [hygiene:warn] pnpm installed but store path unreachable; skipping store prune")
			}
		} else {
			fmt.Fprintln(stderr, "  [hygiene:warn] pnpm installed but store path unreachable; skipping store prune")
		}
	}

	if len(res.staleNpxDirs) > 0 {
		fmt.Fprintf(stdout, "  [hygiene] purging %d verified stale npx runtimes (>30d)...\n", len(res.staleNpxDirs))
		var freedNpx int64
		for _, d := range res.staleNpxDirs {
			sz := dirBytes(d)
			_ = os.RemoveAll(d)
			freedNpx += sz
		}
		fmt.Fprintf(stdout, "  [hygiene] freed %s from verified npx cache\n", fmtBytes(freedNpx))
	}

	if _, err := exec.LookPath("npm"); err == nil {
		_ = exec.Command("npm", "cache", "verify").Run()
	}

	if _, err := exec.LookPath("mise"); err == nil {
		if exec.Command("mise", "prune", "--help").Run() == nil {
			fmt.Fprintln(stdout, "  [hygiene] pruning unused mise tool versions...")
			_ = exec.Command("mise", "prune", "-y").Run()
		} else {
			fmt.Fprintln(stderr, "  [hygiene:warn] mise installed but prune command unsupported; skipping mise prune")
		}
	}
}

func olderThanDays(now, mod time.Time, days int) bool {
	return now.Sub(mod) > time.Duration(days+1)*24*time.Hour
}

func isValidNpxSignature(dir string) bool {
	base := filepath.Base(dir)
	if !hex16Re.MatchString(base) {
		return false
	}
	if _, err := os.Stat(filepath.Join(dir, "package.json")); err == nil {
		return true
	}
	if fi, err := os.Stat(filepath.Join(dir, "node_modules")); err == nil && fi.IsDir() {
		return true
	}
	return false
}

func dirBytes(root string) int64 {
	var total int64
	_ = filepath.WalkDir(root, func(_ string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return nil
		}
		if info, infoErr := d.Info(); infoErr == nil {
			total += info.Size()
		}
		return nil
	})
	return total
}

func fmtBytes(b int64) string {
	switch {
	case b >= 1073741824:
		return fmt.Sprintf("%.1fGB", float64(b)/1073741824.0)
	case b >= 1048576:
		return fmt.Sprintf("%.1fMB", float64(b)/1048576.0)
	case b >= 1024:
		return fmt.Sprintf("%.1fKB", float64(b)/1024.0)
	default:
		return fmt.Sprintf("%dB", b)
	}
}
