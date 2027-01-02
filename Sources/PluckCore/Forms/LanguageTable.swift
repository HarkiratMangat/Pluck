/// What tells languages apart: each sign or word, and how much it speaks for each of them. Written by scripts/languages.py, which counted them in open
/// source projects. The first line of numbers is what each language starts with.
enum LanguageTable {
    static let names = ["C", "C#", "C++", "CSS", "Go", "HTML", "JSON", "Java", "JavaScript", "Kotlin", "PHP", "Python", "Ruby", "Rust", "SQL", "Shell", "Swift", "Text", "TypeScript", "YAML"]
    static let start: [Float] = [-3.9, -6.5, -6.6, -14.6, -8.4, -26.3, -16.9, -10.3, -19.5, -2.1, -9.2, -6.1, -2.2, -10.3, -0.3, -3.5, -7.2, 0.0, -13.2, -4.3]
    static let step: Float = 0.13
    /// A letter for each language, from $ upwards, in the order of `names`, and then the sign. # stands for a backslash.
    static let signs = #"""
tpq|3W$zxAv:BkrP%EiD$;
vtr|U]${xDv<Fkrh<OiQ;
)34T2+X$7<7G8<-0G=AT:
inlwnWompknIQm$]n?nG${
kgijTS$lp)h/?dhF7@f@) ;
BDE.M[lF3E.MJG$YF7ID" "
BDE.M[lF3E.MJH$ZF8ID"
6(-L)50'0/(1-('D$F,S-
hhiulVkimhjJQk$[l9lE^}
KROXQ=POTMP6CP$AQ/S@{
snrju[$rxtpunvmbtesW(
;I;%O7|B?*&T<2$@P4QH" :
snrjt[$rxsptnvoctetW)
RJ^/?|$=;C%;HQ8FF@QC$>
$:'%>y%)9*&0H'$?&)IH</
IMQ$]2|N8K5#UT.GQJSJ^"
$7E%>y%)4*K0G9$@&)L?^<
<LAJNG$QOP4RME<;OSMG.
=:K)>$K3/+4`%5?>EN3a$:
FTD<Oy%LIQEVS#$gPAON= "
$4'%0w%)4*&%C'$R&)KN" >
JLMXP=LKPJK6CN$@N.R@}
QHO$_9hK3O9a#J3rUJI_$"
]fY?oK$]^nXmj][#m#bS$)
Y^fFP|$aO]OML^JVYI]S>
[^g4Ly$bV]ONZ^DLZ(]I<
?9B>A,i7AD@C=NM$CAM.$,
ffcE^{$gkhikgeYlhSiW=
$9'%7s%)9*&0E'$?&)F%^</
$D'%JH%)J5p%JP^fTHW_$
$$'%%r%)4*1%A'$$&)&1class =
fIfGcU%hndd0V]$#_)_?) {
QmO$ORe(R)e6ES;@4AR?^{
FKJXN;CKCIK2?J$>O%A>$}
$`U>%r%b9^[XW'$$KKA1class
@:<>@'V7C;8A=D@$<=E,,
OFQPFR$FlKc`aSjY4O^_' '
$iU%%:%g)*a%4'$$_5&&^public
$$'0%p%)>*&%:'$$&)D:href
$$'%%p%)9*&%9'$$&)>:href =
$$'%%o%)4*&04'$$&)5:< a
$:jE0'%?)W_L^iY<&S%:::
PKQPFS$HmKcaaYk[;]_`'
$iV%4H%g)*a%97J$_I=8public
$$'%<'%))*&%o'$$:)&&$end
$$'%%o%)4*&%4'$$&)1:</ a
702%='%))*&7o74$&)&&^end
=G;AVBq4H:&MAI$FY>Z#: "
7$'%%o%)4*&74J$$&)1:a >
MHCREp$GGN%TIVNIDeTRa
VceRcN$jcj_cLeX[cMjI( )
OOO;U:hJ=J6QPR$4M<V8" ,
8$'F03%))>&9:9$H&]1m^-
K/P/<2$=P?7;nJ63DD9;end
>/&U3K$8j)cE91=.ALX;function
YIc%K@%)`?K9$L$$&<h<const
?='%g:%)O*&B$7$$c91&func
?C=J0?%9e*W]WDf$&9[I' ,
$$'%%j%))*&%4'$$&)&&" href
$$'%%'%))*&ec2$$&58&^def
$$2j%'%))*&0$'$$=9K5transform
$$'j%'%))*&%$'$$&5>&^transform
4$'%%'%))*&ec9$$&<I&def
$$'i%'%))*&%$'$$8)5&transform :
D<B$CF$H8MCWCNIL?j9^$.
>O'Y4D%f?^5Za'$I]LE`@
<<DD$N$@fEY#YDc6%;XB( '
$9'Y%:%f)^&Z^'$$[@&&^@
hFZKb=$;GUCURQaKQWSF*
@EP%03%>H_af>2$HPFU1) :
XFXH;`$@SK?LNAL[AbMf/
^#a7G2$(()Q]Zc>`[Y%Z^#
$$'%f'%)9*&%$'$$])&&^func
=OR%VH%OdE:IOR$6HHfC} )
/X'%%A%)P*Q0][$/&4f8=>
$$'%C'%))*&%$2$h&>%N$then
QFO%K@%)`?&0$I$$&9f<^const
$$'%%'%))*&%$7g$&9&&FROM
$$'%C'%))*&%$2$g&5%N; then
MC>4BN$;(B%TEMFK<i%Uthe
#$V%%'%L)XdX7^$3^F%%->
$$'%%7%)KD&%:`$$eEL8let
$$'0%'%)@*VaR^$4b5;1self
$$'%D'%))*&%$2$g&)%M$fi
:$'%D'%))*&%$2$g&)%Nfi
J;5`@K$@D<0TVNHJPf<Vto
/$'%D'%))*&%$2$g&)%M^fi
`#_$aI$]`Ya_PR.d#D#?return
cYW%ES%XaVb?A2$;&JYAif (
$$'%C=%))*A9>?:h&M;Nthen
$$'%%'%))*&%$'g$&5&&SELECT
FKJ%T:h>VQ8ETV$?D4^@} ,
_Z^$aD$#]Xa^PQ.d[([;^return
$$'f%A%))*&%$'$$&5&&px
<$'P%g%)<*&%0'$$&)&1li
$S'%%<%)O*&%$X$$&5f&) =>
$C'0E3g)P*1AB2>/YBVW: [
I<KD:N$DcB[YXGbP%8RH' )
^#aZDK$((4QTIc@Z[U@Z#
$B'%A'%)@*g%?MTID51B( $
S##C#N$`C_?_Z[3.#;`<( "
638$>6e(P)%68>B.L4XE: {
@46f%7%)9*1%4'$3&)%;: ;
P[[%aRFT_RS0$^$$c9]5^//
$$'%%f%)<*&%0'$$&)&1< li
cYW%`S%XaUb^UX$gUKYW^if
$$'%%'%))*&%$'f$&5&&^SELECT
$0'%%D%)f*M%:'$$&)H&function (
$$'8%f%)<*&%0'$$&)&1li >
$$'%%e%))*&%0'$$&)&1</ li
$$'%f'%))*&7$'P$&)&&:=
I_[5`7%B;C^D7H$<QL_Fstring
$$A%%'%))e&%$9$$&<&&fun
.=:/[?$(F[YWPXdCUDW0^)
Y#^D]O%aF`F`[b$T_K]B" )
87'%S3%)JP&S>H$DAfYM`
^[#%%3%aK*R%$9$$&EL&void
F@?%9'%)>f&0>'$$&5J&val
$$'%?E%)B*e%CEXF>?DE^$
$$'#B'%)MA&B$M$/QFSename :
d][%`U%XaVb`#Y$gXVYXif
3_>$E6Y(BFQ#YbABTCLW$]
$$'e%'%))*&%$'$$&)&&^opacity
$$'e%'%))*&%$'$$&)&&opacity
$$'e%'%))*&%$'$$&)&&opacity :
I>A%7<%4)*?4f9$TIR%Hdo
6/'%Q3%)IP&S>H$DAfVL` `
[=`CYY%9K*FCRc$PIMEH&
8=0$;)A.<*8?=A4?:<<5[
8=0$;)A.<*8?=A4?:<<5]
$/'#%'%))*&%$'$?&5%b- name
36>$86$3M?BNX&cQ4HR]$'
c[Z%N'%T)*SN$&I/19;8int
$/'%G'%);@&F/9$e@)C:$return
O9O$<=$(M)fMPMLTJ@FO\
C<C0;C%?]5QZU7c$&9LJ, '
$$'%%'%)J*&%:_$$a5K5^let
GCBe$=$V[J8:FS8@QQRL^.
$$d%%'%))*&%$Q$$&5&&std ::
$='0%=%)O*OQK'eN&9K>^'
$$d%%'%))*&%$Q$$&<&Jstd
3HP$Y?$UG[YXPYd@WFW0$(
$B'%%'e)L*HGCNA$K)R1$[
6^D$N;$bPIZBYUJ=7QUHnew
]#^$#E$b#]#ZT^KB#I^C) )
$7'%CF%)9*_%4DM`5)%N= $
@95EBL$38F%R<HGA0d>Qand
/:'%7'%))*&0c'$T&B%E$do
TS#BY<%MVXRXO`e$WS#:) ,
$C'%%3e)J*DJBKA$MGR&^]
I38dKR$8M40HU&9O%K4E%
7$'%0'%)4c&0$'$$&5&&^val
$$2EW3%_V^&Z9'$:SCW1import
$$'%%'%))*R%$c$$&9&&# [
$$2%W'%_V^&U$'$$P5V&^import
$$'%@'%))*&%42$c&5%Kif [
@VK%UI%_U#HR]Z$8TXbJ) .
UIF4CC$C[)Q$3HFb%4NK] ;
$$'%%'%)9*&]OY$$^)1&self .
DZ'NWO%F`Q&;9D$<])5;var
$$'K%b%)45&%='$$&)>&div
$$'%%'%)aM&#P'$/OKE@app
$7'%%A%)O*&%JW$$&)b&=> {
$#]%%'%))*Z0='$$&9&&namespace
$$'%%'%5[*&%V7$$X)^&expect (
$$'%%'%))*&%$'b$&)&&SELECT *
$$'%%'%))*&%$'b$&)&&* FROM
LJCK;O$HRJ%^?QDS#aFSin
WKOdH3%EOHHQCJQ$15M&, )
4Y':WM%F`N&%9'$$X)&&^var
A$9%%'%)E*?7$b$$&)F&fn
$4'%7b%)4*&%A'$;&)%5> </
8$&%$'%4ZA54V683XF^0expect
$$'a%'%))*&%$'$$&)&&to {
89'A7'%))*&%9'$#54_=z
$D9<B:Q)B>&UUI$cS<RO" ]
4$'a%3%))*&A$2$$?S&5^to
L[H$;6$VXXX6`N>I[PTI?
A35/3F$((A%UBK.<E]7]with
>RMcE@%JYP:M@EN$?)K&( ,
$$'%%a%))*&%$'$$&)&&li class
M91$/L$CAB%N<NF=PbPPof
QB?0H?d9U=LRPQS$R<W=] ,
$$'%%'%))*a%$'$$&)&&$ this
@614<J$;A9%D<C.>FZ9_on
$$2%%'%))*a%$'$$&)&&this ->
$#Y%%'%))*Z%:'$$&)&&^namespace
$X'%%'%_)*&%$'$$&)&&public void
IO&$@L$8=H%W=GVBBa@Nis
:$'%%'%)a*6%$'$$<)5&, function
<Y6%%3%)H5CQDa<$NPN8) ]
C9<R7)0567<>2-</.(2$, ,
$$'%^3%))*&%U'$$Y)&1nil
$$'%%`%))*&%$'$$&5&:$js
$$'0%a%))*&%0'$$&G&@. js
$$'%%`%))*&%$'$4&A%=modules /
/0'%`'%)4*&%$2$$&)&&func (
/D'%TH%^?U&=CS$$#<A1String
LLL[PX$LRFKQMQTLRLUdname
$$'%%`%))*&%<'$$&)<&< div
$$'%%`%))*&%$'$$&5&&a class
$4'0%a%)9:&;4'$$&G1Ajs
;$F%0<%4[M&M#F$<=#QHit
$$'%%`%))*&%<'$$&):&div >
?$N%%'%J)QHX$^$$YF&&) ->
$$'%%`%44P&C$2$E&N==modules
`GR%%'%O)*D0$'$$&)&&^int
FOG%9K%VSRaJ<J$$&[OKthis
TDO/TO$LXJ5]6VDPW`QTfor
$$9Q%`%)4*&%4'$$&)&1ul
$$'%%'%))*&%$'$$&)&_uses :
$$'_%7%))*&%$'$$&)&&^animation
$$'%%3%))*&;0'$$&L&_uses
$$'_%7%)4*&%$'$$&<&&animation
QN^%0E%GX*G44Y$<&4T:} ;
4$'%%B%?[@[SK'$8YR%Crequest
VWR%%F%Z;*#77M$6VH55static
4$6%%'%5#B&0#'$$&JQ&^it
[@V%Y'%))*&N$X$$W@&&struct
/31A$E$(()0$?1_95R%E^--
$$2%%'%)B*&0$_$$&)5&^fn
$$'%%'%5):&%V'$$8<^&^expect
BKB$`&$HB?%Q;GH@4Q@Ct
_4;Q07%RJPY%97N$&)H&^/*
:$'_%'%))*&%E'$$&E&&^%
/E;%`'%A)=&C$;9$1):&( t
$S6%='%^)W&;E'$$VC>HTest
8/:$;?$;()%46:CJ%^7U: //
>$B%%=%FT*&CF'$/<<_?( {
$$'%%'%#)V&%$'$$V)&&@ Test
/$2%0=%;)*&%7;$J&^1Uhttps :
$$'%%'%)#*&%$2$P&)YA^export
$$'%%_%))*&%<'$$&)8&</ div
/$2%0=%;;*&%7;$K&^1Uhttps
$$'0%3%<4*&0$2$N&Y%]github
$$'%0'%);*^%4IT/1)%?, $
$$'%%'%)4*&0$'$$&KG_actions
$$2%4C%)#*&%$2$Q&)YAexport
$7L%9<%)4*&;4B7$@`:H] (
$$'%4_%)9*&%A'$=&)%5> <
VUTENK%OWMXBWb$[QUVI!
$$'%%'%))*&%$'$$&)^1z .
$$'%%'%))*&%$'$$<5&^on :
^DU00'%F)*10$HB$&5&&char
LII$6J$=DCAO[S6[7TQZ|
$B'%C3])N*1%F7$$K)QY: true
>3&$;B$8VH#EJXD7AWDBuse
$$'^%A%))*&%$'$$&)&&: px
*Z=4;7C$4%3DJ41H>SH@^[
7Z9%47%#H*L%4'?$59M&= new
8/'%97%)^5&4$6$S&B%Cdone
4YY%%K%U4S&%4U$$T)X1> (
$$=%%7%Y>*&%$'$$#):&throws
L$H%X'%)SC&#UP/$:)&&assert
J$H%X'%)RC&#UO$$8)&&^assert
$$'^%?%))*&%$'$$&)&&px ;
$$'%0'%#)W&%E'$$Q)&C$Test
$/'%%'%)^5&%$'$/&)%1done )
4]U%0?%5)*&?$9$$IV1Iusing
#RX5UR%QVQ&#TK$>ZAAQ==
$$'%%'%)[M&YM'$/M9@1app .
ZPYA]:PQDKFZXS$8S<UA, "
/W1$4><UUV[$/1GP;?QEnull
$$'%%'%^)N&%$'$$&)&&assertThat
EK?%%3%ED:D%G_$$5)<5! (
V$#%%'%))*&%$'$$&)&&# include
H0'%_E%)N=&5CN$$&)A&err
$ZL%;D%U]XFTYFB;RNMJget
?86X$E$(W9=W<N3;FXWHfrom
6$'%?'%)4*&F9'$^&9%F[ -
$$'%%'%))@&T$'$$&L&]^with
$$'%%'%)4*GXET$$[)&&^self
$$K%%3%U]UFTUF$$K)H&get (
/$=%%'%))>&%Y'$@&S%Z$|
HLW$HA$NGN%66@CKF^JU//
9/10/>$T>5%$31CR%[;Ucom
/A>%XD%)Q55MKT$?]LJC_
:4'%;<%))*&E72$/&^%Lyou
$$'%%'%))*&%$]$$&)&&^pub
$$'%%'%))*&%$'$$&@&]actions /
$WL%%'%Z)TW%M;$$S<&8^private
$$'%%'%))*&%/]$/&)%%pub
QI?07'%KI5AK:>/$A5_&, (
G$IK$@%)#*X$$6NK%)80' ;
/$'%T'%)]*5>>'$<F)5%req
$E@+@7NAD=A'D>N=D1JJtrue
$#U%%'%))*&7$7$$5B&=^using
$$]%%'%))*&%$'$$&>5&Catch
]$N%%'%))*&0$'$$&)&&char *
$$'%%'%))*#7JW$$<A1&^use
$$'%?'%)45&%$=$R&FC]$ {
C9&$<H$((F%QDF8:?]<Mor
$$2%%'%))*&%$']$&)&&^CREATE
ZBY%%3%D)*&%$'$$&>1&^void
$$;%%'%))*&%$']$&)&&CREATE
$$'%%]%)4*&%$'$$&)&1< ul
$XL%%'%Z)UW4MN$4SF%?private
$$'%%'%])L&%$'$$&)&&^assertThat
$$'%%'%])L&%$'$$&)&&assertThat (
69D#/&$D>4%@6&?3UHD@( .
$:E%C3%<LY&RAVKI@S#Qtest
V$#%%J%)9*&;Q2$3&N>Kinclude
/$F%>R%))*&%>=$6&4A]{ {
$$'%]B%K9E&57'$$15&&http .
$$T%%'%B)VWVV'$$?98&^class
$$']%'%))*&%$'$$&)&&% ,
/$'%%'%))*&9$7$$E9&]with :
$$'%7'%))*&%$'[W1)%:$$
$$'0%'%<4*&%$2$N&X%Ygithub .
$$F%%'%T#Q&TDA$$O@H8. get
@C&$/@$3=MQW/O<=NZWEas
G$6%9'%)]<19>&C6C);0res
9/10/>$;>)%$31CR%[;U. com
$D?%E:Y?N@A5E=#$D)O&true ,
$$'%R'%)#*&0:'$$>)5&( req
>/1$<C$3;<%N9HA:=]%Gbe
$$'%%'%))*&%$'$$19&#run :
<OT%[7%W)S&7$N$$N5K1T
$$'%%'%))*&%$'$$&>&#- on
$$F%%7%])*O94'$$I9&1final
$$'%%'%))*5>$'?#&5%Secho
$KF%%F%RALNS$'$$]>I1try
<0'%ZA%))*&FAM$$WTUFany
/$'%%=%T)Z&%46$:&V%Jorg
$$'%%'%))*&%$'$$&)&#: actions
$$9%%'%<JU&P0B$$&)[1test (
//]J%3%))5&749$8&C%=auto
D/&$$F$A(9%K6GC9%]%Ithat
$$'%%'%))*&%#'$$&)&&" do
$$'%%#%)4*&%4'$$&)&1ul >
$0'%%'%))*&%$'#$&)&&AS
$$'%%<%))*&%$9$/&#%G( https
$/2%0?%<)*&%42$O&[%Ucom /
$7'%9'%)DU&04@$?&)[H^test
$D9%A:Q)C>&UUI$[S<SO[ "
YVP%^HLRY?UWRIR$ORYA[ ]
$$'%%'%))*&%$#$$&)&&mut
$$'%%'%)>*D#CQ$$I)&&( self
$$'%%'%))*&%$'$$&)&#^runs
$$'%%'%))*&%$'$[&)%Recho "
W3GL>&$RDU[K/F;K%QEA^*
$$'%AH%)@*&%=G$#&)%J$ (
$$'%%'%))#&%$'$$&)&&^fun
$$'%%'%))*&%$'$$&)&#runs -
6/&$#K$K=D%;9&C:4L%Ghttp
/>'%#'%<)*&%$7$$&)&&t ,
$$'%%'%)#*&%>'$$&9P&it (
$$'%#'%))*&%$'$$&)&&* testing
$AC%%'%))*&[$T$$&5&&None
$$'%%#%))*&%4'$$&)&&div class
$$'%0'%))*&%$'$#&5%;z "
R$[%%'%))*&%$'$$&)&&include <
4$'%%'%))*&%$'$$&B&#steps
Z$T%%'%))*&%$'$$&)&&# define
$$'%7'%))*&%$'$#&51=- z
$$#%%'%))*&%$7$$&)&C^std
X09%%'%5)*&0$'X$&)&&NULL
$$'%%'%))*&%$'#$&)&&TABLE
$$'%9'%))56%@7#$5)&&^true
$VP0%3%))Z&9:'$/C<%5override
$$'%%'%))*[%$'$;&)%%return $
$$'C0]%)G*JCF'G$1KKOtitle
ZJR$$=$KU)A$3@3>%)F%= ;
$$'%%>%#)*&%$'$$&@&>gson
$$[%%'%))*&%$'$$&)&&const &
Q$J%L'%))*8%L#$$8)&&( &
$$'%#'%5)@&0$'$$&B&&testing .
:@I9IR>)?5&4K>$:@4L]} }
/$;%%:%))*&54'$$1F5#runs
EZUO%:%)G*&%$'$;&)%=; }
$['%%'%M)*&%$'$$&)&&public class
:B2%VA%I[*&DJ;$3&)A%obj
$$6%0'%G)><FL9F6IOE]run
$O'%%'%5D:&0$'$$Z)V?await
$$'%%'%)[=&SD'$$H5@&^app
$$'%%'%))*[%$'$$&5&&$ request
$$'%%'%T)Z&%$'$$&)&:org .
$$'%['%))*&%$'$$&)&&err :=
$0'Y%'%))*&W42$$&G&&^from
$:2N%A%5W*CCG2K$&HWX: '
TOE%C'%IPDKJ7H$DF)]8( (
Z4T%%'%))*&07'$$8CC&define
DG84/F$3(4%X>LFH<ZIInot
$$'%%'%))*&%$'$<&)%[ubuntu
$$'%%[%))*&%4'$$&)&&</ ul
$0'%%'%)[5&%$'$$&)&&( done
$$'%%'%))*&%$'[$&)&&DROP
4$@%#'%5)@&H$'$$EK5&testing
$$'%%'%))*&%$[$$&@&8serde
$$'%%'%))*[%$'$$&)&&public function
B3J9K&$B3<%Z@FAV4;;Ff
$$'%<J%)4*&A/E$41S1Z. .
$$'%%'%))*&%$'$$&)&[ubuntu -
$$'%%'%X)*&%$'$$V)&&) throws
$$'%%'%))*&%$'$$&5&[^uses
$$'%%'%))*[%$'$$&)&&string $
$$'%%'%))*&%$'$$&)&[steps :
EOP@/P$LJ)D$/M6Z%)T>" ;
/$'%%'%))*&%$'$$&)&[^steps
$$'%%'%))*&%$'$$&)&[: ubuntu
$$'%['%))*&%$'$$&)&&. T
$$'%['%))*&%$'$$&)&&t *
$$'%0'%))*&%I'$$19&[^run
$$'[%>%)4*&%$'$$&)&&font
$$'%%'%))*&%49$[5)1A" $
$$'5%A%)T=Y%:7$$8OS5===
$['%%'%))*&%$'$$&5&&. Tests
$$'[%'%))*&%$'$$&)&&deg
$$'%%'%[)*&%$'$$&)&&Override
$$'%%'%[)*&%$'$$&)&&@ Override
$C=%O'%))J&%XV$$&)&&new (
$$'%%:%))5D%/6$:G)B[: $
$$'[%A%))*&%$'$$&)=?color :
$$'[%:%))*&%$'$$&)&&^font
$$'%%'%)[*&%07$$&)&&. expect
9$'%%'%))*&%$'$$&L&[latest
$$'%%'%))*&%$'$$&)&[jobs
$['%%'%))*&7$2$$&>&5Tests
/VQ5PEULSKR%QP#$S@WXfalse
RCP%T=%LYI5Z$O$OSEQF^for
$$'%%3%Y)R&%$'$$&)&&IOException
$$'%%'%))*&%$'$$&)&Zjobs :
$$'%%'%))*&%$'$$&)&Z^jobs
$$'%%'%))5&%$'Z$&)&&FUNCTION
$$'%%'%))*&%$'$$&C&[: |
>$2%9'H))<8472$@&Z1Q$-
$$'Z%<%))*&%$'$$&)&&font -
USV%%'%))*&%$'$$P)&&# endif
$/'W0'F)4*&0$294WE%P: .
$='%F7[)H*&%9G$4K)P1: ,
$$'%%'%Z)*&%$'$$&)&&$Override
$L'%%'%)C:&E72$$Z>UDasync
$$2%0'%)[=&%<'$$?):1res .
$$'%%'%))*&%7'Z4&)%%TEXT
9>A[7'0?)*8F$'E$NC&&, .
88G[36$E()5D/>C5>IE<. )
$$'%%[%)<*J7<'$$&)?&title =
$QJ%%'%TDPY%$'$$O@M:throw
$='%I'W)CD8%N2NBL)DY$true
$$'5%'%Z)*&%F'$$&)8&. class
$Z'%%'%9):&%$'$$&F&&Json
$$'%%D%)Z*&%9'$$&)5&( function
$$'%%'%))*&%$Z$$&)&&serde (
$$'%%'%))*&%$Z$$&)&&[ serde
$$'%Z'%))*&%$'$$=)&&nil {
$$'%<'%))*&%@9[$<9&&^false
X$T%%'%))*&%$'$$&)&&size_t
$$'%%'%))*&%$'$$&>&Z$latest
$$'%%'%))*&%$'$$&)&Z- latest
[9H%7'%)<=1J$2$$5)E&ctx
40'%%'%))*&%$Z$$&)&&u8
=$9%%F%945&J$E$6&[%Iare
$$'%%'%))*&0$'$>&9%Zcheckout
$$'%%'%))*&%$'$$&)&Z/ checkout
$$Z%%'%<)*&%$=$$&5&&:: string
$0'%%'%)Z*&%$'$$&)&&, done
$$'%%'%Z)M&%$'$$&)&&isEqualTo
$$'%%'%Z)M&%$'$$&)&&. isEqualTo
$$'%%'%<)=&%Z'$$&)&&. new
C$K%4'%)G*6YBU$$1)1&str
831$$=$((5%I:EF60Z%Gcan
$$'%%Z%))*&%$'$$&)&&ul class
$$'%<A%))*&%$Z$$B)1&: &
$$'%%'%))*&%$Z$$&A&&derive
/UW%L'%5)*TJ$N4$&>@&bool
$$'%%'%))S&%$J$$X):&: String
$NG%%'%S<LY%$'$$N)J5^throw
$$'%%'%Z)L&%$'$$&)&&isEqualTo (
$$'%%'%))*&%$Z$$&9&&derive (
$$'%%'%))*&%$Z$$&9&&[ derive
USV%%H%))*&%0'$$PG&&endif
$Z'%%'%))*&%$'$$&)&&Tests .
$$'%%'%?Z51<4'$$L9&&request (
:$2%4'%)Z*&4>&@61)5%^res
$$'Z43%))*&0$'$$&)&&^padding
$$'%%'%))*6W?S$$S)1&self )
ULR$ZB$HNO%JGC;RK(%I!=
$$'%%'%S)X&%$'$$&)&&import org
D7?[%A%5)*&%>=$$1@>Ccolor
<$'%Z'%))*&%$G$$&):&, err
$$'Z%3%))*&%$'$$&)&&- px
/$&%$'%))*&$/&Y/%)%%END
$$'%%'%Z)*&%$'$$&)&&gson .
DGK;FI%?#*FF=R$6PPLNdefault
9$'Z7:%5):&54'$$15&&padding
ORN%<'%)M5&7R'$YL)%A$else
$$Z%%'%))*&%$'$$&5&8^auto
4$'%%I%))*&9='$$&Z:Nyour
$$'%Z'%))*&%$'$$&)&&) error
CLX%V?DPQA&FVP$EI<TF{ }
$$'%%'%)<*&U@W$$L)&&self ,
$Z'%%'%C)?&%$'$$&)&&Assert
SDP%%<%LYI670B$$?)R&for (
<$Y%R'%))*&0$L$$&J&:fmt
$$'%%'%))*&%$'$$&)&Zcheckout @
XRQ$GM$HUMISQP9XXEICelse
T$U%%'%))*&%$S$$Q9&&^struct
$9'%O?%DZ*&;?7$$&)1&( obj
40'%F'%)A*&B9?$$&ZME^`
$$'%%'%))*5%$'$X&5%Q^echo
$$'Y%'%))*&%$'$$&)&&( px
$$'%%'%))*&%$'Y$&)&&^DROP
OHE/G9$CQ>RVQSR.UCV0] )
ZLL%%'%D)*FD$'$$&)&&, int
$$'%%'%X)S@%:'$$&9&&class )
9C@%Z'%5)E&%$C$$C5<&T )
TST%%'%))*&%$'$$P)&&$endif
4$'%X'%)R*&5$'$$&)&&assert .
$JF%%F%RALNS$'$$Y)I&^try
$$'%%'%)Z5&DI'$$GA&&^request
$GC%G3NALB=%BC[$E)L&false ,
$$'%%'%)Y*&%$'$$&@1&express
$$2%A7%)J5&00N$$Y)I&( _
TDHCZ&$G;H%FCEJ=4?GFc
$$6Y%@%))*&%$'$/&)%%margin
$$'Y%>%))*&%$'$$&)&&^margin
$$'Z%A%))*&C99$$1)&G: #
$$Y%%'%))*&%$7$$&9&&( std
9$'%%'%))*&%$'Y$&E&&OR
/469Z'%)9>&4K?$:<4?;w
$$'%%:%R9DTOL'$SVH;%response
$$'%%'%<)*&%$2$<&X%Q// github
S02%S'%))*&T9Q$$&)1&len
$Y'%%'%))*&%$'$$&)&&get ;
J$'%Y'%))*&%$'$$&)&&struct {
>9EZ;'%>;B&%$6$3&9C1( -
$$'%%'%))Y&%4'$$C)&&^override
<Y'%%>%CDO&MD'$$BJTDobject
I?;%#?%FJIEIJL$KRIQKerror
$$'%%'%))*&%$'Y$&<&&REPLACE
$/C%H7%)Q<QXN'$/Q5N1= [
=9=%%'%<<*&%Z'$$G)?:? (
$$'%Y'%))*&%$'$$1)&&error {
9$B%X'%)4=&0$K$$?<TH^type
$$'%%'%))*&%$'$$&)&Y^permissions
$$'%%'%))*&%$'$$&)&Ypermissions :
$$'%0<%))*&%/2$Y&9=>" |
?$2%0'%)Y*104'$$&)&&res )
$$'%%'%))*&%$'$$Y)&&) async
$Y'%7'%))*&%H'$$8)5&{ get
$$'%%'%))*&7Y'$$&F&5it '
/9'%=:U)K*&%@>$$I5NW: false
$$'%%E%X)N&%$'$6&)%Hjava
=$&%0H%))5&M8>F=1Y%JThe
$$'%%'%))*&%$'$$&<&Ypermissions
$Y'%0'%G)G&%$'$$&D&8System
/EH%C<%)9W&<RK$3S)RH) }
/42%4E%)4*&I$A/:%Y%Ian
$$'%%'%))*&9$6$LXN%:$in
$$'%%E%Y)L&%$'$$&)&5java .
VGP%D?%HWG:%4'$;5?LH++
UKK%%E%NUEV%=B$$?5P:( !
FM@%<L%)QJ&PR'$Y=<:B^else
$$'%77%))*&0:'YH1)%%DELETE
Q$TVE@%E?T?0C;$3FC=1size
?$'%%<%))*&G$2$$&Y&A$the
PTT4KI$SWKRPIJ8BWIVEvalue
$$'%%'%))*&%$'X$&)&&DELETE FROM
$$'%%'%))*&%$'X$&)&&^DELETE
$$'%%K%)9*&%Y'$<&I%Isite
$$'%%3%T9*V%$'$$&<N&extends
$$'%%'%))*&X$'$P&)%@f "
PMF$OG$DT?R/WIUUD(JN||
4$'%9Y%))*&74>$;&J>Dscript
8/9%H=%)4B&0$2$8Y)CGinit
$CP%LP%Q)Q&%$W$$J)I&> {
$7'%%?%)M*SQT'T$&<IL[ '
>$'%%3%9)>&%Y6$CID1B$?
$4'%%'%))*&%$X$$&9&&Deserialize
=$'%47%))5&L4;$$&Y&Hwill
G$97$G%)VCWMG&NL%9G?= '
$$'%%'%))*&%X'$$&)&&assert_equal
$X'%%'%))*&%$'$$&)&&set ;
$$'%%'%)X*&%$'$$&)D&export default
LLL@WV$MTA>ODL9?NJWQtype
$$'%%'%))*&%$'$$X)&&# expect
$$'%%'%X)K&%$'$$&)&&import java
$$'0%'%>)5&%7'$$J)X&. string
$$X%%'%))*&0$K$$&D&&fmt ::
$/D%=3;)S*&AR'$<&)V5, {
Y$D%7'%)4:&>$'$$&):&( ctx
A81$$;$(()%I3CJ<0Y4DThis
$X'%%'%)):&%$'$$&)&&^Assert
/0'%O'%MDX&57'$$&)&&Buffer
$$'%%'%))*&%X'$$&)&&^assert_equal
7$'%4A%5)?&EW7C$5T1<should
$$'%X'%))*&%$'$$J)&&!= nil
D<@Z%?%);@:C:'$D&9;5, -
$$'%%'%B)X&%$'$$&)&&assertEquals
$X'%%'%C)?&%$'$$&)&&Assert .
$$'%%'%)4*Q%$'$/8)WA: string
$$'%%'%))*&%/'X/&)%%^END
6NH%K'%))*&%@K$XD)%=if !
$$'X%'%))*&%$'$$&)&&from {
$$'%%'%)X*&%$'$$&95&const app
$$'%%C%)K5X%0'$$19N&!==
70?%0'%)9=1502W$=KS5store
$X'%0'%G)D&%$'$$&B&5System .
/>'%OG%9H*@0BY$$L5M5Error
6/'%%C%))*&F$6$6&X5H, and
/$'%H<%)4?&%$2$$Y)@&init (
$$'%%'%))*&%$'X$&)&&RETURN
$$'%%'%))*&%$'$$&)&X- uses
TKV%MD%ISGW0OH$RE4NR&&
;/'%07%4)5&I$D$35Y5E' s
3X:$@9$@SB%KOFI@LPHHset
$X'%%'%))*&%$'$$&)&&using System
/SR%%'%F)T&0$'$$>A&&internal
4:'%Q>%DW*&7A'$$&)1&obj )
$$'%F3Q)4D1%M7$$L5CX$false
$X'%%'%))*&%$'$$&)&&; set
$$'%%'%))*&%X'$$&)&&do |
GC6%>@%LYFL5@'<$:5Q&length
$$'%%'%)):&%$'$$&)&Xmatrix
$<=%%>%K)*&0$X$$I)&&Result
E/=MC&$(C)5/8:?N%O0W--
?/&%$H%9)O&G$EB;BX0Gby
$S'%%3%)M*&%0'$$&)U&typeof
V>R%%'%P9*H%$?$$MB&&^static
$$'X%:%))*&%$;$$&)&?^color
IUR%%'%))*&%$'$/M)%%# if
8$2%%'%BNV&CR;$3AP;@module
PBJCRB$F@I%NFI@Q9YFIs
7$X%%'%))*&%$'$$&)&&typename
$$X%%'%))*&7$'$$&)&&) const
$$'%%'%W)*O%$'$$F)&&final class
/9C%>'%>)5&%$'$$CAX&string (
$$'%N'%)?:&B9?$A5XMA$`
/$>%7'%)H*&ITD$D54AVenv
$$?%%'%9<*&7G'$$5)X1. parse
$$'W%3%))*&%$'$$&)&&px )
$U2%D'%)9@U7$2$$J<1&( string
$4'70C%)M*SOT=S<&>GL' ]
R$I%EM%EQFI%$Q$/V)G5else {
V$A%M'%))*=%MQ$$55&&, &
$$'%S'%))*&T$J$$&)&&len (
$$'%R'%Q)T&%$'$$B9&5^package
$$'%V'%))*&%$'$$&)P&any )
$$'%%'%C)X&%$2$$&)A&. core
$$C%%'%><*&5F9$$5)X1parse (
U/C%0'%))<<MA6$6=UA?* *
$MM%%'%V)R&%$G$$K)J&< T
$MO%%'%V)P&%$F$$J)I&T >
$K'%%'%O9*V%$'$$&)J&throw new
?0M%7'%))S&74UD$I)&&) =
$$'%0W%))*&%4'$$&):&script >
$$6%%'%C)W&%$6$/5)I1core .
$$'%%'%))*&%$'$$W)&&throws ->
/$'%W'%))*&%$'$$&)&&err !=
>=2G>V%>AGGB?=$6CVJQcode
$$'%%'%))*&5$'$$&5&Wv7
$>9%X'%>)*&<@'K$&5>1c .
$$'%%'%A)W&%$'$$&)&&assertEquals (
$$'%0W%))*&%4'$$&):&</ script
$$'%R?%Q)T&E$'$$GH&Opackage
$$'%%'%))*W%$'$$&)&&use Psr
$$'%%'%))*W%$'$$&)&&Psr
$$'%%'%))*W%$'$$&)&&Psr \
7O@%%3%WF*&%$'$$&)E1( new
$/B%%'%>;*&7G>$85?X1parse
$$'%%'%))*&%$'$$&)W&toEqual (
$$'%%'%))*&%$'$$&)W&. toEqual
$$'%%'%))*&%$'$$&)W&toEqual
4$'%%3%)4*X>='$$ID&&request ,
V/&F$A$;4>%/81GL0L9Q$/
$$'%%'%))*&%W'$$&H&1^should
$$K%N'%>4A&W4>$/855Mos
$$W%%'%))*&%0'$$&)&&template <
$$'%%'%))*&%$'W$&)&&^ALTER
$$'%%'%))*&%$'W$&)&&ALTER
$$'W4:%))*&%0'$$&)&&padding :
$$6%%7%C)W&%$D$=8KJ>core
DE=%GG%BTH=VRS$@RIJNpath
$$'%%'%)V*&%$'$$&)N&from '
W$D%%'%)4*&M$'$$&)?&argv
$$'%%'%A)W&%$'$$&)&&^assertEquals
$S;%U'%))*&<$>$/:<%%Name
B$=903%>)*577'$/AAXHnumber
V$K%%'%))*&%$'$$&)&&( void
$$'%%'%))*LU9I$$P)&&= self
U=Q%KF%<)B&RD?$$K)&&) ==
$$'%%'%))*&5$W$$&C&&Some
AF'E%:%5W5&0$=$$&)&&( var
$$'%0'%))*&%$'$W&)%E- f
$$W%4'%)<*&7C'$$&5@&^template
$$'%%'%))*W%$'$$&)&&\ Http
$$'%%'%))*W%$'$$&)&&Http \
$$'%%'%))*&%$W$$&)&&Some (
R$S%%'%)C*&%$'$$&5Q&( const
$$'%%'%))*V%$'$/&)%%Http
H98$V6$8@97NPP?L%;IGr
$T2%DG%U4?&00A$$KD5&Type
$$'%%'%))*&%$'W$&)&&$BEGIN
$$'%%'%))*&%$'W8&)%%^BEGIN
$$'%%'%))*&%$'W8&)%%BEGIN
$42%W'%))*&%$'$$1)&&( w
$$'%%'%)W:K%7'$$:)C&use (
$$'%%'%)WI&%9'$$8)A&. use
DI10$Q$8KE:CB&O=E@LWid
SQP%;'%L)*N<$'4$&)&&( int
V$N%%'%))*&%$'$$19&&unsigned
/D'%C'%))*&W$'$$&5&&True
$$'%%P%)U*&5B'$$&9=1document .
QDI%E>%5QHSRQ>7$Q)Q1] =
=6&EJU$NIBEDU&C>PA=Lbody
K4J%4C%9OG&PT?$$H5T&= {
/$'V%3%))*&%$'$3&)%%- size
365$G2$8B)%>AJB5<GOW^name
$$>0W'%))*<%$'$$&)>&string {
OAG%%<%FVH&%$'$=&)N%) return
$$V%%'%))*&%$'$$&)&&< typename
$$'%%'%))*&%$'V$&)&&^RETURN
WC9G%'%)):&%7'$/&)E1* /
$R'%07%PMKS%0'>$&>J1null )
$I9%U'%)9BO%$7$$@)O&string )
$02%%>%IVC&0@'9$&)O&. length
$$'%W'%)<*&;$'$$&)8&import (
$$'%%'%J)*&%$V$$D)&&Result <
$$'%%'%))*V%$'$$&)&&strict_types =
$$'%%'%))*V%$'$$&)&&( strict_types
$$'%%'%))*V%$'$$&)&&strict_types
$$'%0V%))*&%4'$$&)1&< script
$$=%N'%>)@&V$'$$&)5&os .
$$'%%'%))V&%$'$$&)&&override fun
9$'%%'%))5&L4'$$&V&CIf
$K'%%'%DETS%$'F$&><&= null
$$'%%'%))*V%$'$$&)&&ResponseInterface
A:&$$X$BD<@ECE?<>4A%name =
$$'%%'%))*&%$'$V&)%?- d
R=D0V'%C)?&A9'>$&)A&( c
$$'%%'%))?V%$'$$&)&&declare (
$$'%%'%L;@&;=K$G:O?Vbuild
$$'T%O%)P=&%0C$$&55&display
/02W73%)4*&7$7$$>511left
$$'%%'%))*&%$7$$&)8V^contents
$$'%%'%))VK%$'$$&)&&:: class
$$'%%'%5)*&%V'$$&@1&. to
$$'%%'%))*&%$7$$&)=Vcontents :
$$2W%3%))B&%$2$$B)1&size :
$$'%%V%))*&%$'$$&)&&nbsp
$$'%%V%))*&%$'$$&)&&nbsp ;
$$'%%V%))*&%$'$$&)&&& nbsp
WD6F%'%))*&%$2$$&)DF/*
$$'B%P%)V*19G'$$&E=@document
$$'%%3%V?F?0$I$$1)1&create (
$K'%9'%)9K&%V2$/G5G%^get
$$'%%'%))*&%$V$$&)&&& mut
63&$$=$(()%E8EM6%V%Ehave
$$'%%'%)):V%$'$$&5?1^declare
$$'%%'%))=&L0;$$&V<A` .
M$;%7'%))*&%$'$U&9%=printf
Q$J%T'%)A*&<$B$$&)&&buf
$$6%S3%)RF&0P'$6FC:@require
$/'%<'%V)*K%>'$41)>%< ?
$$'%%'%))*&%='$4&)%V: read
$$'0%V%)4*&%B'$$&)1&p >
$72%9'%))S&%$'$$R5&&Int
$$'%%'%))*V%$'$$&5&&__construct (
$$'%%'%))*V%$'$$&5&&__construct
$$'U%O%))*&%<'$;&)%%- %
$0'%%'%))?V%$'$$&9?1declare
$$'%%7%U)=&J0'$$N>:&Response
$S'%%'%))R&%$'$$>)&&^internal
$$'%%'%))*V%$'$$&)&&\ Message
$$'%V'%))*&%7>$$&)1&$err
/E'%%'%TPF&%$7$$&9N&this .
$$2%%'%5)*&%$V$$&)&&impl
OICBBV$;3?%@H8;O0;@=p
$BW5CC%)@*1DK6$6&EE1template
V$>%%'%))*&%$'$$&)&&void *
$9'%%'%)9*&=$'9$HFV8schema
$$'%%3%O)DT%$'$$&)&&Throwable
$$'%%'%))*&%$V$$&)&&^impl
IGI$I@$AA)?=C=.LWMB@case
C9E9%W%4)*5B/'$;1)@%type =
$$'%%'%))*DV@C$$>)&&, self
$$'%%'%V)*&%$'$$&H&1Gson
$$E%%'%))*&V02$$>)&&print (
/2;R/.?7$01H+><3IC5<. ,
$9'%%'%))*&00'V$&C&@category
$$'%%'%))*&%@V$$&)&&:: Error
;7B%%'%J9LHFN>$IEL%Wread
$$'%%'%))*&V/'$8A5%%^print
$$'%%'%))*U%$H$$&)&&self ::
$$'%%'%))*&%$'V$&)&&DROP TABLE
$$'%%'%))*&%0'J$&9EU^id
$0'%V'%))*&%$'$$&)&&] string
HFI$I&$AA)?/C1.LV4B4^case
$$'%G'%)?*&H09$$&VMA` ,
4$'%%'%))*&%$'$$&)V&( z
/$'%%=%))*&%46$:&V%G. org
$$'%0'%5)*&%$V$$&)&&:: new
$$'%0V%))*&%C'$$&)&&head >
$$'%%V%)4*&%B'$$&)1&</ p
I6G$K6$(J)%@?AFT0=RDn
$OC%S3%))*&%$F$$QF&&Data
@$>%<:%?45CGCD$><REVversion
$$F%%'%)U*&%4'$$&)F&describe (
$$;%%'%))*&%$U$$&)&&Ok
$$'%%'%)U*&%F'$$&)D&^describe
"""#
}
