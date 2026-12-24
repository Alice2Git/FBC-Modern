'' O eroare în procedura care declară tipul local: instanțierile lui se compilează
'' tot după ea, iar compilatorul nu are voie să cadă (tipul era deja șters).
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

type Box( of T )
	as T v
	declare function Get( ) as long
end type

function Box( of T ).Get( ) as long
	return this.v.a
end function

function A2( of T )( byref x as T ) as long
	return x.a + x.lipsa
end function

#print === eroare in procedura ===
sub Test1( )
	type L
		a as long
	end type
	dim b as Box( of L )
	print b.Get( ), nedeclarat
end sub

#print === eroare in corpul generic, pentru un tip local ===
sub Test2( )
	type L
		a as long
	end type
	dim q as L
	print A2( q )
end sub

#print === gata ===
