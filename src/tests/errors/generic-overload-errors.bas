'' Diagnostics for a generic procedure sharing its name with ordinary ones.
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

type U
	as long a
end type

#print === vararg and AS ANY cannot be overloaded, so cannot share a name, in either order ===
declare function va1 cdecl ( byval x as integer, ... ) as long
function va1( of T )( byval x as T ) as long
	return 1
end function

function va2( of T )( byval x as T ) as long
	return 1
end function
declare function va2 cdecl ( byval x as integer, ... ) as long

declare function any1 ( byref x as any ) as long
function any1( of T )( byval x as T ) as long
	return 1
end function

function any2( of T )( byval x as T ) as long
	return 1
end function
declare function any2 ( byref x as any ) as long

#print === ANY PTR is an ordinary type: no error ===
declare function anyptr ( byval x as any ptr ) as long
function anyptr( of T )( byval x as T ) as long
	return 1
end function

#print === neither fits: the messages are those of the overloads, no matching / ambiguous ===
declare function J overload ( byval x as single, byval y as double ) as string
declare function J overload ( byval x as double, byval y as single ) as string
function J( of T )( byref x as const T, byref y as T ptr ) as string
	return ""
end function

dim as U k
print J( k, 1 )
print J( k )
print J( 1, 2 )

#print === a call without ( of ) cannot infer the type, no overload takes it ===
declare function R overload ( byval x as long ) as string
function R( of T )( byval x as U ) as T
	return x.a
end function
print R( k )

#print === an array is not taken by a generic without an array parameter ===
declare function Ar overload ( byval x as long ) as string
function Ar( of T )( byref x as const T ) as string
	return ""
end function
dim as long arr( 0 to 3 )
print Ar( arr() )
