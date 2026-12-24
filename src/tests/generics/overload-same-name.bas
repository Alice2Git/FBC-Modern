' TEST_MODE : COMPILE_AND_RUN_OK

'' A generic procedure and ordinary overloads with the same name.
''
'' Both sit in the same hash chain, and a name lookup returned the one declared
'' last.  Declared after the overloads, the generic took every call, an exactly
'' matching one included, without a message; declared before them, a call only
'' the generic could take was error 99 (No matching overloaded function).
''
'' The rule, whatever the declaration order:
''   1. an overload whose parameter types are the arguments' own (a conversion
''      the generic would need as well does not count),
''   2. the generic, if its type arguments can be inferred and it fits,
''   3. the overloads again, conversions included.
'' '( of ... )' written out always means the generic.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type U
	as long a
end type

type Parent extends object
	as long a
end type

type Child extends Parent
	as long b
end type

type Pair( of T )
	as T x, y
end type

'' ---- the same set in three declaration orders ------------------------------

#macro DeclOverloads( NM )
	function NM overload ( byval x as longint ) as string
		return "longint"
	end function
	function NM overload ( byref x as const string ) as string
		return "string"
	end function
	function NM overload ( byval x as double, byval w as long = 3 ) as string
		return "double" & w
	end function
	function NM overload ( byref x as const Parent ) as string
		return "parent"
	end function
	function NM overload ( byval p as zstring ptr, byval w as long ) as string
		return "zptr"
	end function
	function NM overload ( a() as long ) as string
		return "array"
	end function
	function NM overload ( byval f as function( byval x as long ) as long ) as string
		return "fnptr"
	end function
	function NM overload ( ) as string
		return "none"
	end function
#endmacro

#macro DeclGeneric( NM )
	function NM( of T )( byref x as const T ) as string
		return "generic"
	end function
#endmacro

DeclOverloads( Last )
DeclGeneric( Last )

DeclGeneric( First )
DeclOverloads( First )

function Middle overload ( byval x as longint ) as string
	return "longint"
end function
DeclGeneric( Middle )
function Middle overload ( byref x as const string ) as string
	return "string"
end function

function plusone( byval x as long ) as long
	return x + 1
end function

#macro CheckAll( NM )
	scope
		dim as longint n = 3
		dim as const longint cn = 4
		dim as short sh = 1
		dim as U k
		dim as Parent p
		dim as Child c
		dim as Pair( of long ) pl
		dim as string s = "abc"
		dim as zstring * 10 z = "abc"
		dim as string * 10 fs = "abc"
		dim as zstring ptr zp = @z
		dim as long arr( 0 to 3 )

		'' exact
		assert_( NM( n ) = "longint" )
		assert_( NM( cn ) = "longint" )
		assert_( NM( 3ll ) = "longint" )
		assert_( NM( s ) = "string" )
		assert_( NM( s + "x" ) = "string" )
		assert_( NM( 1.5 ) = "double3" )
		assert_( NM( 1.5, 7l ) = "double7" )
		assert_( NM( p ) = "parent" )
		assert_( NM( zp, 3l ) = "zptr" )
		assert_( NM( arr() ) = "array" )
		assert_( NM( @plusone ) = "fnptr" )
		assert_( NM( ) = "none" )
		assert_( NM = "none" )

		'' a literal, a ZSTRING and a STRING * N count as STRING, as they do
		'' for inference
		assert_( NM( "abc" ) = "string" )
		assert_( NM( z ) = "string" )
		assert_( NM( *zp ) = "string" )
		assert_( NM( fs ) = "string" )

		'' nothing exact: the generic, even where an overload would convert
		assert_( NM( k ) = "generic" )
		assert_( NM( pl ) = "generic" )
		assert_( NM( sh ) = "generic" )
		assert_( NM( zp ) = "generic" )
		assert_( NM( c ) = "generic" )

		'' the generic has one parameter: converting overloads take the rest
		assert_( NM( n, 3 ) = "double3" )
		assert_( NM( s, 3 ) = "zptr" )

		'' type arguments written out
		assert_( NM( of longint )( n ) = "generic" )
		assert_( NM( of string )( s ) = "generic" )
	end scope
#endmacro

CheckAll( Last )
CheckAll( First )

scope
	dim as longint n
	dim as string s
	dim as U k
	assert_( Middle( n ) = "longint" )
	assert_( Middle( s ) = "string" )
	assert_( Middle( k ) = "generic" )
	assert_( Middle( of longint )( n ) = "generic" )
end scope

'' ---- one ordinary procedure, without OVERLOAD ------------------------------

function OneA( byval x as longint ) as string
	return "longint"
end function
DeclGeneric( OneA )

DeclGeneric( OneB )
function OneB( byval x as longint ) as string
	return "longint"
end function

assert_( OneA( 1ll ) = "longint" )
assert_( OneA( 1.5 ) = "generic" )
assert_( OneB( 1ll ) = "longint" )
assert_( OneB( 1.5 ) = "generic" )

'' ---- statements, with and without parentheses; SUBs ------------------------

dim shared as string called

#macro DeclSubOverload( NM )
	sub NM overload ( byval x as longint )
		called = "longint"
	end sub
	sub NM overload ( byref x as const string, byref y as const string )
		called = "2 strings"
	end sub
#endmacro

#macro DeclSubGeneric( NM )
	sub NM( of T )( byref x as T )
		called = "generic"
	end sub
#endmacro

DeclSubOverload( SubLast )
DeclSubGeneric( SubLast )
DeclSubGeneric( SubFirst )
DeclSubOverload( SubFirst )

#macro CheckStmt( stmt, expected )
	called = ""
	stmt
	assert_( called = expected )
#endmacro

#macro CheckSubs( NM )
	scope
		dim as longint n
		dim as U k
		CheckStmt( NM( n ), "longint" )
		CheckStmt( NM n, "longint" )
		CheckStmt( NM( k ), "generic" )
		CheckStmt( NM k, "generic" )
		called = "" : NM "a", "b"
		assert_( called = "2 strings" )
		called = "" : NM( "a", "b" )
		assert_( called = "2 strings" )
		CheckStmt( NM( of longint )( n ), "generic" )
	end scope
#endmacro

CheckSubs( SubLast )
CheckSubs( SubFirst )

'' ---- the result set through the function's name; @name ---------------------

DeclGeneric( ByName )
declare function ByName overload ( byval x as longint ) as string
function ByName( byval x as longint ) as string
	ByName = "by name " & x
end function

scope
	dim as function( byval x as longint ) as string fp = @ByName
	assert_( ByName( 5ll ) = "by name 5" )
	assert_( fp( 6 ) = "by name 6" )
end scope

'' ---- a generic that calls back into the overloads ---------------------------
'' The case the rule exists for: the generic handles the compound types and the
'' overloads the simple ones, prototyped before or defined after it.

declare function ToText overload ( byval x as longint ) as string
declare function ToText overload ( byref x as const string ) as string

function ToText( of T )( byref p as const Pair( of T ) ) as string
	return "(" + ToText( p.x ) + "," + ToText( p.y ) + ")"
end function

function ToText( byval x as longint ) as string
	return str( x )
end function

function ToText( byref x as const string ) as string
	return "'" + x + "'"
end function

scope
	dim as Pair( of longint ) pl = ( 1, 2 )
	dim as Pair( of string ) ps
	ps.x = "a" : ps.y = "b"
	dim as Pair( of Pair( of longint ) ) pp
	assert_( ToText( pl ) = "(1,2)" )
	assert_( ToText( ps ) = "('a','b')" )
	assert_( ToText( pp ) = "((0,0),(0,0))" )
	'' not a Pair, and no exact overload: LONG converts to LONGINT
	assert_( ToText( 5l ) = "5" )
end scope

'' ---- a generic that is inferred but does not take the arguments -------------
'' T is bound by the first parameter; the second, a LONG, does not take a
'' STRING.  The call goes to the overload, and the generic's body -- an error
'' for INTEGER -- must not be compiled.

function Fits overload ( byval x as long, byref s as const string ) as string
	return "long, string"
end function
function Fits( of T )( byref x as const T, byval n as long ) as string
	return "generic " & x.a
end function

scope
	dim as integer i = 1
	dim as string s
	dim as U k = ( 7 )
	assert_( Fits( i, s ) = "long, string" )
	assert_( Fits( k, 1 ) = "generic 7" )
end scope

'' ... and one that was refused first and called later still gets its body
function Later overload ( byval x as long, byref s as const string ) as string
	return "long, string"
end function
function Later( of T )( byref x as const T, byval n as long ) as string
	return "generic " & sizeof( T )
end function

scope
	dim as short i = 1
	assert_( Later( i, "a" ) = "long, string" )
	assert_( Later( of short )( i, 1 ) = "generic 2" )
end scope
scope
	dim as byte i = 1
	assert_( Later( i, "a" ) = "long, string" )
	assert_( Later( i, 1 ) = "generic 1" )
end scope

'' ---- defaults, a type parameter only in the result --------------------------

function Deflt( of T )( byref x as const T, byval a as long = 1, byval b as long = 2 ) as string
	return "generic " & a & b
end function
function Deflt overload ( byval x as longint, byval a as long = 5 ) as string
	return "longint " & a
end function

function Conv( of T )( byval x as long ) as T
	return x
end function
function Conv overload ( byval x as longint ) as string
	return "longint"
end function

scope
	dim as U k
	assert_( Deflt( 1ll ) = "longint 5" )
	'' 6 is an INTEGER; both would convert it to LONG, so it does not count
	assert_( Deflt( 1ll, 6 ) = "longint 6" )
	assert_( Deflt( 1l, 6 ) = "generic 62" )
	'' only the generic has a third parameter
	assert_( Deflt( 1ll, , 7 ) = "generic 17" )
	assert_( Deflt( k ) = "generic 12" )
	assert_( Deflt( k, , 9 ) = "generic 19" )
	'' the generic cannot be inferred
	assert_( Conv( 1l ) = "longint" )
	assert_( Conv( of short )( 4 ) = 4 )
end scope

'' ---- namespaces, lambdas ----------------------------------------------------

namespace Ns
	DeclOverloads( Q )
	DeclGeneric( Q )
	function inside( byval x as longint ) as string
		dim as U k
		return Q( x ) + " " + Q( k )
	end function
end namespace

scope
	dim as U k
	assert_( Ns.Q( 1ll ) = "longint" )
	assert_( Ns.Q( k ) = "generic" )
	assert_( Ns.Q( of longint )( 1 ) = "generic" )
	assert_( Ns.inside( 1 ) = "longint generic" )
end scope

function Apply( of F )( byval fn as F, byval x as long ) as long
	return fn( x )
end function
function Apply overload ( byval fn as function( byval x as long ) as long, byval x as long ) as long
	return -1
end function

scope
	dim as long ten = 10
	'' without captures it is a procedure pointer, with them a type of its own
	assert_( Apply( function( byval x as long ) as long : return x + 1 : end function, 5l ) = -1 )
	assert_( Apply( function[byval ten]( byval x as long ) as long : return x + ten : end function, 5l ) = 15 )
end scope
