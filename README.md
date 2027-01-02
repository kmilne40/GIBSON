<p align="center"><img src="gibson-mainframe/gibson/assets/system370.png" width="640" alt="GIBSON"></p>

<h1 align="center">GIBSON</h1>

<p align="center"><b>A deliberately vulnerable z/OS mainframe simulator for learning, teaching and penetration testing, on one laptop.</b></p>

<p align="center">
  <a href="../../releases/latest"><img alt="Download" src="https://img.shields.io/badge/download-latest%20release-10204f"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/Linux%20%7C%20WSL%20%7C%20Windows%20%7C%20Docker-1ea75d">
  <a href="LICENSE.md"><img alt="Licence" src="https://img.shields.io/badge/licence-community%20and%20educational-ff8a5c"></a>
  <img alt="IBM software required" src="https://img.shields.io/badge/IBM%20software%20required-none-10204f">
</p>

GIBSON is a self-contained mainframe education and penetration-testing lab. At its heart is a simulated IBM z/OS-style mainframe, written in Python, with a master console and a real IPL sequence, TSO logons over TN3270, ISPF panels and an editor, JCL and JES2, an FTP server that understands datasets, a UNIX System Services shell, a RACF-style security database, CICS and Db2-style services, a banking application with its own API, an SMTP listener, a zSecure-style alerting feed and a web dashboard. It runs on a laptop, it contains no IBM software, and it is meant to be broken.

The kit also installs **PHOSPHOR**, a TN3270 terminal emulator and audit toolkit, and the **Pen-Test Shell**, a browser-based Linux shell with the course tools on its path (`ezrecon`, `zniff`, `cicspwn`, `tshocker`, `injector`, `nje-assess`, `njejcl`, `gibson-scan` and more) wrapping real `nmap`, `hydra`, `nikto` and John the Ripper. The shell's sandbox only allows targets inside the lab and the fictional `sighberbank.com` domain, so you can practise freely without touching a real system.

> **GIBSON is deliberately vulnerable.** It starts in its training profile with weak passwords and misconfigurations on purpose. Run it on your own machine or a lab virtual machine and do not expose its ports to an untrusted network.

## Who it is for

- **People learning the mainframe** who have no mainframe to learn on: the book *Learn The Mainframe With Gibson* takes you from the first logon through TSO, ISPF, JCL, REXX, CICS, Db2 and security on this simulator, and the [YouTube series](https://www.youtube.com/@cybercoachkev) walks the same path episode by episode.
- **Security testers** who need to understand the platform they are asked to assess, with a target that cannot hurt anyone. GIBSON is the lab for *Hacking Mainframes* (No Starch Press, forthcoming).
- **Tutors and universities** who want a class of students each running a mainframe on their own laptop, with a CTF mode and exercises ready to hand out.
- **Mainframe teams** rehearsing audits, SMF-based detection and incident response without a test LPAR.

## Get it running

| You have | Do this |
| --- | --- |
| Linux, or Windows with WSL 2 | Download `GIBSON-MAINFRAME-COMPLETE.zip` from the [latest release](../../releases/latest), unzip it, run `./install_gibson.sh --venv`, then `./gibsonctl.sh start`. The full walk-through, from a bare machine to your first TSO logon, is in **[docs/INSTALL.md](docs/INSTALL.md)**. |
| Windows, no WSL | The [Gibson-Windows-Setup release](../../releases) installs a native Windows edition. |
| Docker | `docker compose up` in `gibson-mainframe/`; see `docker-ctl.sh`. |

After the IPL, the web dashboard is at `http://localhost:8443/`, the Pen-Test Shell at `http://localhost:8022/`, TSO on port 23, FTP on port 21 and USS on port 2022. Default accounts, passwords and every port are listed in [docs/INSTALL.md](docs/INSTALL.md#16-default-accounts-passwords-and-ports). Allow ten minutes for the install and five to thirty more if you let it build the Pen-Test Shell's security tools.

## What is inside

| Area | Simulated |
| --- | --- |
| Console and IPL | Master console with a real reply-driven IPL, operator commands, system messages |
| TSO and ISPF | Logon over TN3270, READY prompt, ISPF primary menu, dataset list, editor, job output viewing, REXX |
| Batch | JCL, JES2 spool, job classes, output viewing, FTP job submission |
| Datasets and files | PDS and sequential datasets, dataset-aware FTP, USS file system with a shell |
| Security | RACF-style users, groups, profiles, passwords and authorities; SMF-style audit records; a zSecure-style alert feed; ICSF master-key events |
| Subsystems | CICS with transactions and the FILEA sample, Db2 with SPUFI-style SQL, a banking application with API, SMTP, NJE |
| Languages | COBOL and HLASM runtimes for the course programs |
| Tooling | PHOSPHOR terminal, the Pen-Test Shell, CTF mode, a web dashboard, Docker packaging |

`gibson-mainframe/KNOWN_LIMITATIONS.md` says what is not simulated, and `gibson-mainframe/DOCS_INDEX.md` indexes the engineering notes.

## The books and the course

*Learn The Mainframe With Gibson* (Neuro Training Ltd, paperback on Amazon) is the hands-on guide to z/OS concepts, subsystems and security written around this simulator. *Hacking Mainframes* (No Starch Press) is forthcoming and uses GIBSON as its lab. The MOST course (Mainframe Offensive Security Tester) runs on a larger, networked GIBSON range.

## Contributing and support

Bug reports with the exact screen or message are the most useful thing you can send; open an issue. Questions about using GIBSON belong in Discussions. Pull requests are welcome for fixes and for making a simulated behaviour closer to the real z/OS; please say which real behaviour you are matching.

## Licence

GIBSON is released under the [GIBSON Community and Educational Licence](LICENSE.md): free for personal learning, community education, academic teaching and non-commercial research, with commercial rights reserved. If you want to use GIBSON in paid training or a commercial product, get in touch through [offensivesec.org](https://offensivesec.org).

IBM, z/OS, RACF, CICS, Db2, TSO, ISPF and JES2 are trademarks of International Business Machines Corporation. GIBSON is an independent educational project, is not affiliated with or endorsed by IBM, and contains no IBM software.

---

Written by Kev Milne, [OffensiveSec.org](https://offensivesec.org), Neuro Training Ltd, Livingston, Scotland.
