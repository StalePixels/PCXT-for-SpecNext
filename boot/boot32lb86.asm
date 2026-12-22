; This is an LBA-enabled FreeDOS FAT32 boot sector (single sector!)
; for the 8086 / 8088 and later CPUs.
; You can use and copy source code and binaries under the terms of the
; GNU Public License (GPL), version 2 or newer. See www.gnu.org for more.

; Based on earlier work by FreeDOS kernel hackers, modified heavily by
; Eric Auer and Jon Gentle in 7 / 2003.
; Modified 12 / 2026: 8086 version of boot/boot32lb.asm, FreeDOS kernel.
;
; Features: Uses LBA and calculates all variables from BPB/EBPB data,
; thus making partition move / resize / image-restore easier. FreeDOS
; can boot from FAT32 partitions which start > 8 GB boundary with this
; boot sector. Disk geometry knowledge is not needed for booting.
;
; Windows uses 2-3 sectors for booting (sector stage, statistics sector,
; filesystem stage). Only using 1 sector for FreeDOS makes multi-booting
; of FreeDOS and Windows on the same filesystem easier.
;
; Requirements: LBA BIOS (INT 13h function 42h) and 8086 or better CPU.
; Without an LBA BIOS, use the CHS-only boot sector (problems: you cannot
; boot from > 8 GB boundary, cannot move / resize / ... without applying
; SYS again if you use the CHS-only FAT32 boot sector).
;
; FAT12 / FAT16 hints: Use the older CHS-only boot sector unless you
; have to boot from > 8 GB. The LBA-and-CHS FAT12 / FAT16 boot sector
; needs applying SYS again after move / resize / ... a variant of that
; boot sector without CHS support but with better move / resize / ...
; support would be good for use on LBA harddisks.


; Memory layout for the FreeDOS FAT32 single stage boot process:
;
;	...
;	|-------| 1FE0h:7E00h = 27C00h (159 KiB)
;	|BOOTSEC| loader relocates itself here first thing,
;	|RELOC.	|  before loading root directory/FAT/kernel file
;	|-------| 1FE0h:7C00h = 27A00h (158 KiB)
;	| STACK | below relocated loader, above FAT sector (size 22 KiB)
;	...
;	|-------| 2200h:2000h = 24000h (144 KiB)
;	|  FAT  | (only 1 sector buffered, maximum sector size 8 KiB)
;	|-------| 2200h:0000h = 22000h (136 KiB)
;	...
;	|-------| 0000h:7E00h = 07E00h (31.5 KiB)
;	|BOOTSEC| overwritten by the kernel, so the
;	|ORIGIN | bootsector relocates itself up...
;	|-------| 0000h:7C00h = 07C00h (31 KiB)
;	...
;	|-------|
;	|KERNEL	| maximum size 128 KiB (overwrites bootsec origin)
;	|LOADED	| (holds 1 sector directory buffer before kernel file load)
;	|-------| 0060h:0000h = 00600h (1.5 KiB)
;	...
; The kernel load segment may be patched using the SYS /L switch.
;  We support values between 0x60 and 0x200 here, with file size
;  of up to 128 KiB (rounded to cluster size). Default is 0x60.

		cpu	8086		; no 186+ instruction may be used

                ; NOTE: sys must be updated if magic offsets change
%assign ISFAT1216DUAL 0
	%include "magic.mac"


segment	.text

		org	0x7c00		; this is a boot sector

Entry:		jmp	short real_start
		nop

;	bp is initialized to 7c00h
; %define bsOemName	bp+0x03	; OEM label (8)
%define bsBytesPerSec	bp+0x0b ; bytes/sector (dw)
%define bsSecPerClust	bp+0x0d	; sectors/allocation unit (db)
%define bsResSectors	bp+0x0e	; # reserved sectors (dw)
%define bsFATs		bp+0x10	; # of fats (db)
; %define bsRootDirEnts	bp+0x11	; # of root dir entries (dw, 0 for FAT32)
			; (FAT32 has root dir in a cluster chain)
; %define bsSectors	bp+0x13	; # sectors total in image (dw, 0 for FAT32)
			; (if 0 use nSectorHuge even if FAT16)
; %define bsMedia	bp+0x15	; media descriptor: fd=2side9sec, etc... (db)
; %define sectPerFat	bp+0x16	; # sectors in a fat (dw, 0 for FAT32)
			; (FAT32 always uses xsectPerFat)
%define sectPerTrack	bp+0x18	; # sectors/track
; %define nHeads	bp+0x1a	; # heads (dw)
%define nHidden		bp+0x1c	; # hidden sectors (dd)
; %define nSectorHuge	bp+0x20	; # sectors if > 65536 (dd)
%define xsectPerFat	bp+0x24	; Sectors/Fat (dd)
			; +0x28 dw flags (for fat mirroring)
			; +0x2a dw filesystem version (usually 0)
%define xrootClst	bp+0x2c	; Starting cluster of root directory (dd)
			; +0x30 dw -1 or sector number of fs.-info sector
			; +0x32 dw -1 or sector number of boot sector backup
			; (+0x34 .. +0x3f reserved)
%define drive		bp+0x40	; Drive number
%define loadsegoff_60	bp+loadseg_off-Entry

%define LOADSEG		0x0060

%define FATSEG		0x2200

%define fat_sector	bp+0x44		; last accessed FAT sector (dd)
					; (overwriting unused bytes)
%define fat_start	bp+0x48		; first FAT sector (dd)
					; (overwriting unused bytes)
%define data_start	bp+0x4c		; first data sector (dd)
					; (overwriting unused bytes)

		times   52h - ($ - $$) db 0
		; The filesystem ID is used by lDOS's instsect (by ecm)
		;  by default to validate that the filesystem matches.
		db "FAT32"
		times   5Ah - ($ - $$) db 32
		; not used: [0x42] = byte 0x29 (ext boot param flag)
		; [0x43] = dword serial
		; [0x47] = label (padded with 00, 11 bytes)
		; [0x52] = "FAT32",32,32,32 (not used by Windows)
		; ([0x5a] is where FreeDOS parts start)

; 32-bit sector and cluster numbers are held in DX:AX.

;-----------------------------------------------------------------------
; ENTRY
;-----------------------------------------------------------------------

real_start:	cld
		cli
		sub	ax, ax
		mov	ds, ax
		mov	bp, 0x7c00

		mov	ax, 0x1FE0
		mov	es, ax
		mov	si, bp
		mov	di, bp
		mov	cx, 0x0100
		rep	movsw		; move boot code to 0x1FE0:0x7C00
		jmp	word 0x1FE0:cont

loadseg_off	dw	0
	magicoffset "loadseg", 78h
		dw	LOADSEG

; -------------

cont:		mov	ds, ax
		mov	ss, ax		; stack and BP-relative moves up, too
                lea     sp, [bp-0x20]
		sti
	magicoffset "set unit", 82h
		mov	[drive], dl	; BIOS passes drive number in DL

%ifndef QUIET
		mov	si, msg_LoadFreeDOS
		call	print		; modifies AX BX SI
%else ; ensure code after this still at same location
		times 6 nop
%endif

; -------------

;	CALCPARAMS: figure out where FAT and DATA area starts
;	(modifies AX CX DX, sets fat_start and data_start variables)

calc_params:	mov	ax, [nHidden]
		mov	dx, [nHidden+2]
		add	ax, [bsResSectors]
		adc	dx, byte 0
		mov	[fat_start], ax		; first FAT sector
		mov	[fat_start+2], dx

		mov	cx, [bsFATs]		; the byte after the bsFATs db
						; is 0 by FAT32 definition
cp_add_fat:	add	ax, [xsectPerFat]
		adc	dx, [xsectPerFat+2]
		loop	cp_add_fat
		mov	[data_start], ax	; first DATA sector
		mov	[data_start+2], dx

		mov	[fat_sector], cx	; init buffer status: sector 0
		mov	[fat_sector+2], cx	; is never a FAT sector

; -------------

; FINDFILE:	Searches for the file in the root directory.
; Returns:	DX:AX = first cluster of file

		mov	ax, [xrootClst]		; root dir cluster
		mov	dx, [xrootClst+2]

ff_next_clust:	push	dx			; save cluster
		push	ax
		call	convert_cluster
		jc	boot_error		; EOC encountered
		; CX is sectors in cluster, DX:AX is sector

ff_next_sector:	les	bx, [loadsegoff_60]	; load to loadseg:0
		call	readDisk
		xor	di, di			; first dir. entry in this sector

		; Search for KERNEL.SYS file name, and find start cluster.
ff_next_entry:	push	cx
		mov	cx, 11
		mov	si, filename
		repe	cmpsb
		pop	cx			; (keeps the flags)
		jz	ff_done		; note that di now is at dirent+11

		add	di, byte 0x20		; next directory entry
		and	di, strict word 0xffe0	; (the imm8 form of AND is not
						; in Intel's 8086 opcode list)
		cmp	di, [bsBytesPerSec]	; end of sector reached?
		jnz	ff_next_entry

		loop	ff_next_sector		; next sector in cluster

		pop	ax			; restore current cluster
		pop	dx
		call	next_cluster		; find next cluster
		jmp	short ff_next_clust

ff_done:	mov	dx, [es:di+0x14-11]	; get cluster number HI
		mov	ax, [es:di+0x1A-11]	; get cluster number LO

		sub	bx, bx			; ES points to LOADSEG
						; (kernel -> ES:BX)

; -------------

read_kernel:	push	dx
		push	ax
		call	convert_cluster
		jc	boot_success		; EOC encountered - done
		; CX is sectors in cluster, DX:AX is sector

rk_in_cluster:	call	readDisk
		loop	rk_in_cluster		; loop over sect. in cluster

		pop	ax
		pop	dx
		call	next_cluster
		jmp	short read_kernel

;-----------------------------------------------------------------------

boot_success:
		mov	dl, [drive]		; for Enhanced DR-DOS load
		mov	dh, 0
		mov	bl, dl			; for FreeDOS load
		jmp	far [loadsegoff_60]

;-----------------------------------------------------------------------

boot_error:	mov	si, msg_BootError
		call	print			; modifies AX BX SI

wait_key:	xor	ah,ah
		int	0x16			; wait for a key
reboot:		int	0x19			; reboot the machine

;-----------------------------------------------------------------------

; given a cluster number, find the number of the next cluster in
; the FAT chain. Needs fat_start.
; input:	DX:AX - cluster
; output:	DX:AX - next cluster
; modifies	CX SI DI

next_cluster:	push	es
		push	bx

		mov	cx, [bsBytesPerSec]
		shr	cx, 1
		shr	cx, 1			; FAT entries per sector

		; Divide in two steps: the quotient can exceed 16 bits.
		mov	si, ax
		xchg	ax, dx
		xor	dx, dx
		div	cx
		xchg	ax, si			; SI is quotient HI
		div	cx			; AX is quotient LO
		mov	di, dx
		shl	di, 1
		shl	di, 1			; offset of entry in sector
		mov	dx, si

		add	ax, [fat_start]		; absolute sector number now
		adc	dx, [fat_start+2]

		mov	bx, FATSEG
		mov	es, bx
		sub	bx, bx

		cmp	ax, [fat_sector]	; already buffered?
		jne	cn_read
		cmp	dx, [fat_sector+2]
		je	cn_buffered
cn_read:	mov	[fat_sector], ax	; number of buffered sector
		mov	[fat_sector+2], dx
		call	readDisk

cn_buffered:	les	ax, [es:di]		; read next cluster number
		mov	dx, es
		and	dh, 0x0f		; mask out top 4 bits

		pop	bx
		pop	es
		ret

;-----------------------------------------------------------------------

; Convert cluster number to the absolute sector number
; ... or return carry if EndOfChain! Needs data_start.
; input:	DX:AX - target cluster
; output:	DX:AX - absolute sector
;		CX - sectors per cluster, 1 to 256
;		carry clear
;		(if carry set, DX:AX unchanged, end of chain)

convert_cluster:
		cmp	ax, 0xfff8	; if end of cluster chain...
		mov	cx, dx
		sbb	cx, 0x0fff	; (DX:AX >= 0x0ffffff8)
		cmc
		jc	cc_return	; indicate EOC by carry

		; sector = (cluster-2) * clustersize + data_start
		sub	ax, byte 2
		sbb	dx, byte 0

		mov	ch, [bsSecPerClust]	; a power of 2, 0 means 256
		dec	ch		; spc - 1, has one bit set for each
		mov	cl, ch		; doubling of the cluster number
cc_double:	shr	ch, 1
		jnc	cc_doubled
		shl	ax, 1
		rcl	dx, 1
		jmp	short cc_double
cc_doubled:	inc	cx		; CH is 0 here, so CX is spc

		add	ax, [data_start]
		adc	dx, [data_start+2]
		; here, carry is unset (unless parameters are wrong)
cc_return:	ret

;-----------------------------------------------------------------------

; PRINT - prints string DS:SI
; modifies AX BX SI

printchar:	xor	bx, bx		; video page 0
		mov	ah, 0x0e	; print it
		int	0x10		; via TTY mode
print:		lodsb			; get token
		cmp	al, 0		; end of string?
		jne	printchar	; until done
		ret			; return to caller

;-----------------------------------------------------------------------

; Read a sector from disk, using LBA. Retries until the read succeeds.
; input:	DX:AX - 32-bit DOS sector number
;		ES:BX - destination buffer
;		(will be filled with 1 sector of data)
; output:	ES:BX points one byte after the last byte read.
;		DX:AX - next sector
; modifies	SI

readDisk:	push	cx

read_next:	xor	cx, cx
		push	cx
		push	cx	; [C] sector number high 32bit
		push	dx
		push	ax	; [8] sector number low 32bit
		push	es	; [6] buffer segment
		push	bx	; [4] buffer offset
		inc	cx
		push	cx	; [2] 1 sector (word)
		mov	cl, 16
		push	cx	; [0] size of parameter block (word)
		mov	si, sp
		mov	dl, [drive]
		mov	ah, 42h	; disk read
		int	0x13
		jnc	read_done	; jump if no error

		xor	ah, ah		; else, reset and retry
		int	0x13
		stc

read_done:	pop	cx		; remove parameter block from stack
		pop	cx		; (without changing flags!)
		pop	bx
		pop	es
		pop	ax
		pop	dx
		pop	cx
		pop	cx
		jc	read_next

		inc	ax			; next sector
		jnz	no_carry
		inc	dx
no_carry:	add	bx, [bsBytesPerSec]
		jnc	no_incr_es		; if overflow...

		mov	cx, es
		add	ch, 0x10		; ...add 1000h to ES
		mov	es, cx

no_incr_es:	pop	cx
		ret

;-----------------------------------------------------------------------

msg_LoadFreeDOS db "Loading FreeDOS ",0

       times 0x01ee-$+$$ db 0

msg_BootError	db "No "
		; currently, only "kernel.sys not found" gives a message,
		; but read errors in data or root or fat sectors do not.

	magicoffset "kernel name", 1F1h
filename	db "KERNEL  SYS"

sign		dw 0, 0xAA55
		; Win9x uses all 4 bytes as magic value here.
