'' 'arr()' (tablou fără index) folosit ca valoare într-o expresie.
''
'' 'print arr() + 1' făcea compilatorul să cadă, iar 'dim x as long = arr()'
'' compila fără nicio eroare.  Nodul AST NIDXARRAY are tipul elementului, deci
'' trecea de verificările de tip.  'arr()' ca argument e în array-arg-errors.bas.
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

type U
	a as long
	b as long
	z( 0 to 3 ) as long
end type

type C
	v as long
	declare constructor( )
	declare constructor( byval x as long )
	declare operator let( byref x as const C )
	declare operator cast( ) as long
end type

type A
	v as long
	declare constructor( )
	declare constructor( x( ) as long )
	declare operator let( x( ) as long )
	declare operator +=( x( ) as long )
end type

type Z extends zstring
	v as long
	declare operator cast( ) byref as zstring
end type

enum E
	e1
end enum

dim shared arr( 0 to 3 ) as long
dim shared darr( ) as long
dim shared iarr( 0 to 3 ) as integer
dim shared uiarr( 0 to 3 ) as uinteger
dim shared farr( 0 to 3 ) as double
dim shared barr( 0 to 3 ) as boolean
dim shared earr( 0 to 3 ) as E
dim shared parr( 0 to 3 ) as long ptr
dim shared sarr( 0 to 3 ) as string
dim shared zarr( 0 to 3 ) as zstring * 8
dim shared warr( 0 to 3 ) as wstring * 8
dim shared uarr( 0 to 3 ) as U
dim shared carr( 0 to 3 ) as C
dim shared zuarr( 0 to 3 ) as Z
dim shared l as long, b as boolean, p as long ptr, s as string, u1 as U, c1 as C

#print === operatori binari ===
print arr() + 1
print 1 + arr()
print arr() + arr()
print (arr()) + 1
print u1.z() + 1
print darr() + 1
print farr() * 2
print earr() - 1
print barr() and true
print parr() + 1
print arr() = 1
print arr() andalso 1
print 1 orelse arr()
print sarr() + "a"
print "a" & sarr()
print sarr() = "a"
print warr() + "a"
print uarr() + 1
print carr() + 1

#print === operatori unari ===
print -arr()
print +arr()
print not arr()
print -carr()
print abs( arr() )
print sqr( farr() )
print *parr()
print @arr()

#print === conversii ===
print clng( farr() )
print clng( arr() )
print cast( double, arr() )
print cptr( any ptr, parr() )
print str( parr() )
print chr( arr() )
print chr( 65, arr() )
print strptr( sarr() )

#print === initializare ===
dim x1 as long = arr()
dim x2 as long = darr()
dim x3 as long = u1.z()
dim x4 as long = (arr())
dim x5 as double = arr()
dim x6 as boolean = barr()
dim x7 as long ptr = parr()
dim x8 as string = sarr()
dim x9 as E = earr()
dim x10 as U = uarr()
dim x11 as C = carr()
dim shared x12 as long = arr()
static x13 as long = arr()
dim x14( 0 to 1 ) as long = { 1, arr() }
dim byref x15 as long = arr()
var x16 = arr()
var x17 = sarr()
var x18 = uarr()
p = new long( arr() )

#print === atribuire ===
l = arr()
l = u1.z()
s = sarr()
p = parr()
u1 = uarr()
c1 = carr()
arr( 0 ) = arr()
arr() = 1
arr() = darr()
uarr() = u1
l += arr()
s += sarr()
s &= sarr()
arr() += 1

#print === index si limite ===
l = arr( arr() )
l = arr( iarr() )
l = darr( iarr() )
l = p[iarr()]
print s[iarr()]
redim darr( arr() )
redim darr( 0 to iarr() )
print lbound( arr, farr() )

#print === iif ===
print iif( 1, arr(), 2 )
print iif( l, arr(), 2 )
print iif( l, 2, arr() )
print iif( l, arr(), arr() )
print iif( arr(), 1, 2 )
print iif( l, sarr(), "a" )
u1 = iif( l, uarr(), u1 )

#print === return si function = ===
function f1( ) as long
	return arr()
end function
function f2( ) as long
	function = arr()
end function
function f3( ) as string
	return sarr()
end function
function f4( ) as U
	return uarr()
end function
function f5( ) as U
	function = uarr()
end function
function f6( ) as C
	return carr()
end function
function f7( ) byref as long
	return arr()
end function
function f8( ) byref as U
	function = uarr()
end function

#print === select case ===
select case arr()
case 1
end select
select case sarr()
case "a"
end select
select case zuarr()
case "a"
end select
select case as const uiarr()
case 1
end select
select case l
case arr()
end select
select case l
case 1 to arr()
end select
select case l
case is > arr()
end select
select case s
case sarr()
end select

#print === if, while, do, for, with, on ===
if arr() then print
if carr() then print
if not arr() then print
while arr()
wend
do until arr()
loop
do
loop while arr()
for i as long = arr() to 2
next
for i as long = 0 to arr()
next
with uarr()
end with
on uiarr() goto lab
lab:

#print === print, poke, cva_arg ===
print parr()
print zuarr()
write parr()
poke arr, 1
print peek( long, iarr() )
sub v1 cdecl( byval n as long, ... )
	dim va as cva_list
	cva_start( va, n )
	print cva_arg( uarr(), long )
	cva_end( va )
end sub

#print === folosiri valide, fara eroare ===
declare sub t1( x( ) as long )
declare sub t2( x( ) as any )
t1( arr() )
t1( darr() )
t1( u1.z() )
t2( sarr() )
print lbound( arr ), ubound( u1.z() )
print sizeof( arr )
dim y1 as typeof( arr )
redim darr( 0 to 3 )
redim preserve darr( 0 to 5 )
erase darr
put #1, , arr()
get #1, , arr()
dim a1 as A = arr()
dim a2 as A = A( arr() )
dim a3( 0 to 1 ) as A = { arr(), darr() }
a1 = arr()
a1 = u1.z()
a1 += arr()
function f9( ) as A
	return arr()
end function
function f10( ) as A
	function = arr()
end function
