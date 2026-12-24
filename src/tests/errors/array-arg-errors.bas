'' 'arr()' dat unui parametru care nu e tablou.
''
'' Era segfault în compilator la un parametru BYREF, iar la unul BYVAL argumentul
'' dispărea fără niciun mesaj.
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

type U
	z( 0 to 3 ) as long
end type

type C
	v as long
	declare constructor( byref r as long )
end type

dim shared arr( 0 to 3 ) as long
dim shared darr( ) as long
dim shared sarr( 0 to 1 ) as string
dim shared uarr( 0 to 1 ) as U
dim shared u1 as U

#print === procedura generica ===
function G( of T )( byref x as const T ) as long
	return 1
end function
function GV( of T )( byval x as T ) as long
	return 1
end function
print G( arr() )
print G( darr() )
print G( of long )( arr() )
G( u1.z() )
print GV( arr() )

#print === un parametru tablou il ia, fara eroare ===
function GA( of T )( x( ) as T ) as long
	return ubound( x )
end function
print GA( arr() )
print GA( of long )( darr() )

#print === procedura normala, BYREF ===
declare sub R1( byref x as const long )
declare sub R2( byref x as string )
declare sub R3( byref x as any )
declare sub R4( byref x as C )
R1( arr() )
R1( u1.z() )
R2( sarr() )
R3( arr() )
R4( arr() )

#print === BYVAL, vararg, PRINT ===
declare sub V1( byval x as long )
declare sub V2( byval x as U )
declare sub V3 cdecl( byval n as long, ... )
V1( arr() )
V2( uarr() )
V3( 1, arr() )
print arr()
