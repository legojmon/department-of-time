<#
.SYNOPSIS
    Runs a program on a Windows desktop of its own, so none of its windows can appear.

.DESCRIPTION
    A window moved off the screen still takes the keyboard focus, sits in the task bar, and
    comes back when the program goes full screen. This starts the program on a second desktop
    that is never shown instead. It renders as usual, on the GPU. Output and exit code come
    through, and the program ends with this script (a job object), so nothing is left behind
    when a run is stopped.

    Dot-source it and call Invoke-Hidden, or run it directly.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\hidden.ps1 .tools\godot\Godot_v4.8-stable_win64_console.exe --path game
#>
$script:HiddenSource = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

public static class HiddenDesktop
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct StartupInfo
    {
        public int cb; public string reserved; public string desktop; public string title;
        public int x, y, width, height, xChars, yChars, fill, flags;
        public short show, reserved2; public IntPtr reserved3, input, output, error;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct ProcessInfo { public IntPtr process, thread; public int processId, threadId; }
    [StructLayout(LayoutKind.Sequential)]
    struct JobLimits
    {
        public long processTime, jobTime; public uint flags; public UIntPtr minSet, maxSet;
        public uint active; public UIntPtr affinity; public uint priority, scheduling;
        public ulong io0, io1, io2, io3, io4, io5;
        public UIntPtr processMemory, jobMemory, peakProcess, peakJob;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktopW(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessW(string app, StringBuilder line, IntPtr a, IntPtr b, bool inherit, uint flags, IntPtr env, string dir, ref StartupInfo info, out ProcessInfo made);
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
    [DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr handle, uint mask, uint flags);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr process, out int code);
    [DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateJobObjectW(IntPtr security, string name);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr job, int kind, ref JobLimits limits, int size);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);

    public static int Run(string commandLine, string directory, long timeoutMs)
    {
        const string name = "dot_hidden";
        IntPtr desktop = CreateDesktopW(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
        if (desktop == IntPtr.Zero) throw new Win32Exception();
        IntPtr job = CreateJobObjectW(IntPtr.Zero, null);
        try
        {
            JobLimits limits = new JobLimits();
            limits.flags = 0x2000; // everything in the job ends when the job is closed
            if (!SetInformationJobObject(job, 9, ref limits, Marshal.SizeOf(limits))) throw new Win32Exception();
            StartupInfo info = new StartupInfo();
            info.cb = Marshal.SizeOf(info);
            info.desktop = "winsta0\\" + name;
            info.flags = 0x100;
            info.input = GetStdHandle(-10); info.output = GetStdHandle(-11); info.error = GetStdHandle(-12);
            SetHandleInformation(info.output, 1, 1);
            SetHandleInformation(info.error, 1, 1);
            ProcessInfo made;
            // Suspended until it is in the job; no console window of its own.
            if (!CreateProcessW(null, new StringBuilder(commandLine), IntPtr.Zero, IntPtr.Zero, true, 0x08000004, IntPtr.Zero, directory, ref info, out made))
                throw new Win32Exception();
            if (!AssignProcessToJobObject(job, made.process))
            {
                int error = Marshal.GetLastWin32Error();
                TerminateProcess(made.process, 1);
                throw new Win32Exception(error);
            }
            ResumeThread(made.thread);
            DateTime end = DateTime.UtcNow.AddMilliseconds(timeoutMs);
            int code = 124; // out of time: closing the job ends the program
            while (WaitForSingleObject(made.process, 200) == 0x102)
                if (timeoutMs > 0 && DateTime.UtcNow > end) goto done;
            GetExitCodeProcess(made.process, out code);
        done:
            CloseHandle(made.thread);
            CloseHandle(made.process);
            return code;
        }
        finally
        {
            CloseHandle(job);
            CloseDesktop(desktop);
        }
    }
}
'@

function Invoke-Hidden {
    param([string] $Program, [string[]] $Arguments, [int] $TimeoutSeconds = 0)
    if (-not ('HiddenDesktop' -as [type])) {
        Add-Type -TypeDefinition $script:HiddenSource
    }
    # Unseen is also unheard: nothing plays through the owner's speakers.
    if ((Split-Path -Leaf $Program) -like 'Godot*' -and $Arguments -notcontains '--audio-driver') {
        $Arguments = @('--audio-driver', 'Dummy') + $Arguments
    }
    $line = (@($Program) + $Arguments | ForEach-Object {
            if ($_ -match '[\s"]' -or $_ -eq '') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
        }) -join ' '
    return [HiddenDesktop]::Run($line, (Get-Location).Path, [long] $TimeoutSeconds * 1000)
}

if ($MyInvocation.InvocationName -ne '.' -and $args.Count -gt 0) {
    $program = (Resolve-Path -LiteralPath $args[0]).Path
    $rest = @($args | Select-Object -Skip 1 | ForEach-Object { "$_" })
    exit (Invoke-Hidden $program $rest)
}
