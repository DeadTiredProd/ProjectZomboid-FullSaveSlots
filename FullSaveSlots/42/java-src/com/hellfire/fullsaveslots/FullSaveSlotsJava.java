package com.hellfire.fullsaveslots;

import java.io.IOException;
import java.nio.file.FileVisitResult;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.SimpleFileVisitor;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentMap;
import java.util.concurrent.atomic.AtomicBoolean;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.ZomboidFileSystem;

/** Java file operations exposed to the Full Save Slots Lua UI through ZombieBuddy. */
public final class FullSaveSlotsJava {
    private static final ConcurrentMap<String, CopyJob> COPY_JOBS = new ConcurrentHashMap<>();
    private static final AtomicBoolean COPY_RUNNING = new AtomicBoolean(false);

    private FullSaveSlotsJava() {
    }

    @LuaMethod(name = "fullSaveSlotsBeginCopy", global = true)
    public static String beginCopy(String sourceValue, String destinationValue) {
        final Path saveRoot;
        final Path source;
        final Path destination;
        try {
            String saveDir = ZomboidFileSystem.instance.getSaveDir();
            if (saveDir == null || saveDir.isBlank()) {
                return error("Project Zomboid has not initialized its save directory.");
            }
            saveRoot = Path.of(saveDir).toAbsolutePath().normalize();
            source = Path.of(sourceValue).toAbsolutePath().normalize();
            destination = Path.of(destinationValue).toAbsolutePath().normalize();
            validatePaths(saveRoot, source, destination);
        } catch (Exception exception) {
            return error(message(exception));
        }

        if (!COPY_RUNNING.compareAndSet(false, true)) {
            return error("Another save copy is already running.");
        }

        String jobId = UUID.randomUUID().toString();
        CopyJob job = new CopyJob();
        COPY_JOBS.put(jobId, job);
        purgeFinishedJobs();

        Thread worker = new Thread(() -> {
            Path temporary = destination.resolveSibling(destination.getFileName() + "__fullslots_copying_" + jobId);
            try {
                if (Files.exists(destination)) {
                    throw new IOException("That slot name is already in use.");
                }
                Files.createDirectory(temporary);
                copyTree(source, temporary);
                if (Files.exists(destination)) {
                    throw new IOException("That slot name was created while the copy was running.");
                }
                Files.move(temporary, destination);
                job.result = "OK";
            } catch (Throwable throwable) {
                try {
                    deleteTree(temporary);
                } catch (Exception ignored) {
                    // Keep the original error for the in-game message.
                }
                job.result = error(message(throwable));
                System.err.println("[FullSaveSlots] Save copy failed: " + message(throwable));
            } finally {
                job.finishedAt = System.currentTimeMillis();
                COPY_RUNNING.set(false);
            }
        }, "FullSaveSlots-copy-" + jobId.substring(0, 8));
        worker.setDaemon(true);
        try {
            worker.start();
        } catch (Throwable throwable) {
            COPY_JOBS.remove(jobId);
            COPY_RUNNING.set(false);
            return error(message(throwable));
        }
        return jobId;
    }

    @LuaMethod(name = "fullSaveSlotsCopyStatus", global = true)
    public static String copyStatus(String jobId) {
        CopyJob job = COPY_JOBS.get(jobId);
        return job == null ? error("The save-copy result expired. Retry the slot operation.") : job.result;
    }

    @LuaMethod(name = "fullSaveSlotsForgetCopy", global = true)
    public static void forgetCopy(String jobId) {
        if (jobId != null) {
            COPY_JOBS.remove(jobId);
        }
    }

    private static void validatePaths(Path saveRoot, Path source, Path destination) throws IOException {
        if (!source.startsWith(saveRoot) || !destination.startsWith(saveRoot)) {
            throw new IOException("Save slots must stay inside Project Zomboid's Saves folder.");
        }
        if (source.equals(destination)) {
            throw new IOException("The source and destination slots must be different.");
        }
        if (source.getParent() == null || !source.getParent().equals(destination.getParent())) {
            throw new IOException("Source and destination must be slots in the same game mode.");
        }
        if (saveRoot.relativize(source).getNameCount() != 2
                || saveRoot.relativize(destination).getNameCount() != 2) {
            throw new IOException("Only complete game-mode save folders can be copied.");
        }
        String slotName = destination.getFileName().toString();
        if (!slotName.matches("[A-Za-z0-9 _-]{1,48}")) {
            throw new IOException("The new slot name contains unsupported characters.");
        }
        if (!Files.isDirectory(source)) {
            throw new IOException("The source save folder does not exist.");
        }
        if (Files.exists(destination)) {
            throw new IOException("That slot name is already in use for this game mode.");
        }
    }

    private static void copyTree(Path source, Path destination) throws IOException {
        Files.walkFileTree(source, new SimpleFileVisitor<Path>() {
            @Override
            public FileVisitResult preVisitDirectory(Path directory, BasicFileAttributes attributes) throws IOException {
                if (attributes.isSymbolicLink()) {
                    throw new IOException("Save folders containing symbolic links cannot be copied safely.");
                }
                Files.createDirectories(destination.resolve(source.relativize(directory)));
                return FileVisitResult.CONTINUE;
            }

            @Override
            public FileVisitResult visitFile(Path file, BasicFileAttributes attributes) throws IOException {
                if (attributes.isSymbolicLink() || !attributes.isRegularFile()) {
                    throw new IOException("The save folder contains an unsupported file type.");
                }
                Files.copy(file, destination.resolve(source.relativize(file)));
                return FileVisitResult.CONTINUE;
            }
        });
    }

    private static void deleteTree(Path root) throws IOException {
        if (root == null || !Files.exists(root)) {
            return;
        }
        Files.walkFileTree(root, new SimpleFileVisitor<Path>() {
            @Override
            public FileVisitResult visitFile(Path file, BasicFileAttributes attributes) throws IOException {
                Files.deleteIfExists(file);
                return FileVisitResult.CONTINUE;
            }

            @Override
            public FileVisitResult postVisitDirectory(Path directory, IOException exception) throws IOException {
                if (exception != null) {
                    throw exception;
                }
                Files.deleteIfExists(directory);
                return FileVisitResult.CONTINUE;
            }
        });
    }

    private static void purgeFinishedJobs() {
        long cutoff = System.currentTimeMillis() - 600_000L;
        for (String id : COPY_JOBS.keySet()) {
            CopyJob job = COPY_JOBS.get(id);
            if (job != null && job.finishedAt > 0 && job.finishedAt < cutoff) {
                COPY_JOBS.remove(id, job);
            }
        }
    }

    private static String error(String detail) {
        return "ERROR:" + detail.replace('\r', ' ').replace('\n', ' ');
    }

    private static String message(Throwable throwable) {
        String detail = throwable.getMessage();
        if (detail == null || detail.isBlank()) {
            detail = throwable.getClass().getSimpleName();
        }
        return detail.length() > 240 ? detail.substring(0, 240) : detail;
    }

    private static final class CopyJob {
        private volatile String result = "RUNNING";
        private volatile long finishedAt;
    }
}
