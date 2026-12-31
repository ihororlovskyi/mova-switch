# VM tests of MovaSwitch

They install MovaSwitch in a disposable macOS VM, give it the two permissions it needs, check it and delete the VM.
No person and no password take part. The Mac you work on is not touched: `run` and `functional` open no window on it, and its
clipboard, folders, Keychain and permissions are not shared with the VM.

Everything the tests need is in this repository.

## On a new Mac

1. An Apple Silicon Mac, Xcode with [XcodeGen](https://github.com/yonaskolb/XcodeGen), and [Tart](https://tart.run). Tart is found in `PATH`,
   `/Applications` and `~/Applications`, or through the variable `TART`.
2. From the root of the repository:

   ```sh
   scripts/vm-test.sh setup --download  # once: the image of macOS (about 30 GB) and the clean VM made from it
   scripts/vm-test.sh doctor            # what is ready; starts nothing
   ```

There is nothing to configure and no secret: the VM is described in [app.py](app.py), and its account `admin` exists only in the
image.

## Every day

```sh
scripts/vm-test.sh run                      # life cycle of the released version
scripts/vm-test.sh run --candidate <path>   # the same with an .app or its ZIP as the update
scripts/vm-test.sh functional               # what the app does, for the last commit
scripts/vm-test.sh functional --candidate <commit, .app or ZIP>
scripts/vm-test.sh open --candidate <path>  # the same installation in a window, for a person
scripts/vm-test.sh prepare                  # once: keeps a VM with the released app ready to use
scripts/vm-test.sh run --profile ready      # starts from that VM instead of the clean one
```

`open` leaves the VM running and prints the command that stops and deletes it. Every other command deletes its VM, also after a
failure or Control-C.

macOS allows two running VMs. When both places are taken the command names them and stops, or waits with `--wait MINUTES`. It
never stops a VM it did not start, and neither should you.

## Results

There are two verdicts, and one never stands for the other:

1. **Lifecycle** (`run`): installation, first start, both permissions, update, restart of macOS, uninstall.
2. **Functional** (`functional`): what a user does with the app. The functions and the checks that prove them are in `app.py`.

| Verdict | Exit code | Meaning |
| --- | --- | --- |
| `PASS` | 0 | every check was made and passed |
| `FAIL` | 1 | a check failed, or there is no report to judge |
| `NOT RUN` | 2 | nothing was started |
| `INCOMPLETE` | 3 | nothing failed, but something was not tested. This is no pass |

`build/vm/<time>` holds `report.md` and `report.json` with every check, screenshots, and `lifecycle.json` or `functional.json`:
the same fields in both, `contract`, `app`, `kind`, `verdict`, `exit code`, `version`, `commit`, `functions` and `apart`.

`APART` in the output names what no VM can show: a physical keyboard and apps of other makers. Check that on a Mac.

## Permissions without a password

System Settings asks for an administrator before it moves a switch of Accessibility or Input Monitoring. The runner types no
password. Inside the clone, and only after the guest has said that it is a virtual machine, it lets System Settings change
without one (`security authorizationdb`), moves the switch in the window as a user does, and puts the rules of macOS back. The
proof is what the menu of MovaSwitch says, because the switch moves before macOS has decided. When macOS asks for a password all
the same, the check is `skipped` and the verdict `INCOMPLETE`: use `open` and allow it by hand.

Tried with macOS 14.8 in the VM. Another macOS can ask for other rights: `RIGHTS` in `auth.py` says how to see them. SIP is off
in the images of Cirrus Labs.

## What is typed

`functional` enables an English and a Ukrainian layout, presses keys by their codes in TextEdit and reads the text. The words
are made up for the test. Without a Ukrainian spelling dictionary in the image the app fixes nothing, and the verdict is
`INCOMPLETE`.


## Rules

1. Never put a real account, key or password into the VM or into a test.
2. Never run the commands of these scripts that change the guest on a Mac.
3. The clean VM is only cloned. The tests refuse to start when it is running.
4. What was skipped is not tested, whatever the reason is.

## Later: CI on a Mac of its own

GitHub's runners cannot start a VM, so nothing here runs in CI now. On a dedicated Apple Silicon Mac the same commands work
without a person: `doctor` ends with 2 while something is missing, `--wait` queues, the exit codes are above, and `build/vm`
is the artifact to keep. The user of that Mac has to be logged in. Run one job at a time, and never one for a pull request of a
stranger: a build runs its code on that Mac before the VM starts.

## Files

1. `vmtest.py` is the command, `tartvm.py` the VM and the report, `ui.swift` looks at windows and presses keys inside the guest.
2. `functional.py` starts `scripts/test-vm.py` and judges its report. The contract of that script is at its top.
3. `app.py` is what is special about MovaSwitch, `auth.py` its permissions, `typing.swift` the keys and the layouts.
4. After a change run `python3 scripts/vm/test_vmtest.py`, which needs no VM, then `run` and `functional`.
