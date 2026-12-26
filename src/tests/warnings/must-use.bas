'' TYPE ... MUST_USE: discarding a BYVAL function result of such a type warns

#include once "fb/result.bi"
#include once "fb/optional.bi"

type Plain
	as long x
end type

type Marked must_use
	as long x
end type

'' a big result, returned through a hidden pointer, with a destructor
type Big must_use
	as string s
	as double d( 7 )
end type

type Derived extends Marked
	as long y
end type

'' MUST_USE is matched by text, so it stays an ordinary identifier
dim as long must_use = 3
must_use += 1

function GetPlain( ) as Plain
	return type( 1 )
end function

function GetMarked( ) as Marked
	return type( 2 )
end function

function GetBig( ) as Big
	dim as Big b
	return b
end function

function GetDerived( ) as Derived
	dim as Derived d
	return d
end function

function RefMarked( ) byref as Marked
	static as Marked m
	return m
end function

function Parse( byref s as const string ) as FB.Result( of long, string )
	if( len( s ) = 0 ) then
		return FB.Fail( of long, string )( "empty" )
	end if
	return FB.Ok( of long, string )( valint( s ) )
end function

function Find( byval k as long ) as FB.Optional( of long )
	if( k > 0 ) then
		return FB.Some( k )
	end if
	return FB.None( of long )( )
end function

type Svc
	as long k
	declare function Load( ) as FB.Result( of long, string )
end type

function Svc.Load( ) as FB.Result( of long, string )
	return FB.Ok( of long, string )( this.k )
end function

type Box( of T )
	as T v
	declare function Get( ) as FB.Optional( of T )
end type

function Box( of T ).Get( ) as FB.Optional( of T )
	return FB.Some( this.v )
end function

namespace NS
	function Lookup( ) as FB.Optional( of string )
		return FB.Some( "x" )
	end function
end namespace

#print "no warnings:"
GetPlain( )
RefMarked( )
GetDerived( )
dim as Marked m = GetMarked( )
var r = Parse( "12" )
print r.IsOk( ), Find( 0 ).HasValue( ), GetMarked( ).x, must_use

#print "1 warning each:"
GetMarked( )
GetBig( )
Parse( "12" )
Find( 1 )
dim as Svc sv
sv.Load( )
NS.Lookup( )
FB.Ok( of long, string )( 1 )
dim as Box( of long ) bx
bx.Get( )
'' printr-un pointer la procedură, numele e al tipului
dim pmarked as function( ) as Marked = @GetMarked
pmarked( )
