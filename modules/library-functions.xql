xquery version "3.1";

module namespace library-functions="http://exist-db.org/apps/writerslibrary/library-functions";

import module namespace config="http://exist-db.org/apps/writerslibrary/config" at "config.xqm";
import module namespace templates="http://exist-db.org/xquery/html-templating" ;

declare option exist:serialize "method=html5 media-type=text/html";

(:
 : Name of a second, third or fourth author, printed first name first.
 : Authors encoded with <firstname>/<lastname> children are printed from
 : those; an author given as a single string -- <author>Lucy Dale</author>,
 : the form the spreadsheet importer writes for further authors -- is printed
 : as it stands.
 :)
declare function library-functions:furtherAuthorName($author as element()?) {
    if ($author/firstname or $author/lastname) then
        ($author/firstname/node(), xs:string(" "), $author/lastname/node())
    else
        $author/node()
};

declare variable $library-functions:page-labels := config:resolve("resources/page-labels.xml")/labels;

(: Display name for a <pagenumber> value; the stored value stays the page's ID. :)
declare function library-functions:page-label($nr as xs:string?) as xs:string {
    let $nr := normalize-space($nr)
    let $base := replace($nr, "\d+$", "")
    let $label := $library-functions:page-labels/label[lower-case(@key) eq lower-case($base)]
    return
        if ($base ne "" and exists($label)) then
            normalize-space($label || " " || substring($nr, string-length($base) + 1))
        else $nr
};

(: Page reference in running text: "p." only for numbered pages (arabic, roman, or with r/v). :)
declare function library-functions:page-ref($nr as xs:string?) as xs:string {
    if (matches(normalize-space($nr), "^(\d+[rv]?|[ivxlc]+[rv]?)$", "i"))
    then "p. " || library-functions:page-label($nr)
    else library-functions:page-label($nr)
};

(: 
 : This module contains functions that are used by library-book-view.xql, library-browse.xql and
 : search.xql. All three of these views need a function that constructs the bibliography, for instance.
 : That's the most important function in here: library-functions:getBibliography. But there's other small
 : things in here too.
 :)



(: 
   This function creates the bibliographic details as found in the browse view (library-browse.xql)
   and the book view (library-book.xql), based on stuff encoded in <module type="bibl">.
   In the browse view it also gets a parameter $highlight, to create the highlighting in bold of the
   current sorting category.
:)
(: Abbreviated role printed before an editor's name; unknown roles verbatim, none = "ed.". :)
declare function library-functions:editorRole($type as xs:string?) as xs:string {
    let $t := lower-case(normalize-space($type))
    return
        if ($t = ('', 'ed', 'ed.', 'editor', 'edited')) then "ed."
        else if ($t = ('eds', 'eds.', 'editors')) then "eds."
        else if ($t = ('trans', 'trans.', 'tr.', 'translator', 'translation', 'translated')) then "trans."
        else if ($t = ('ill', 'ill.', 'illus.', 'illustrator', 'illustrations', 'illustrated')) then "ill."
        else if ($t = ('intro', 'intro.', 'introduction')) then "intro."
        else normalize-space($type)
};

declare function library-functions:getBibliography($biblModule as node(), $highlight as xs:string?) {

(: $biblModule: this function gets passed the node <module type="bibl">...</module>.
 :
 : $highlight: in the browse views the current sorting choice (author, title, date, place,...) 
 : is highlighted in bold. This is done through the $highlight param. Eg: the url "/sample-library/browse/Title-O.html"
 : passes along a value "Title" of the $highlight param.
 :
 : There is a slight difference in css between browse view and book view. 
 : In the controller, all "book view" pages get a "view" parameter with the value "book". 
 : All browse pages don't have a view param, so there the value of the view param is nothing. 
 :)
let $view := request:get-parameter("view","")

(: Author(s)
 : *********
 : 
 : The convention for authors is a bit complicated (and tiresome);
 : One author: Proust, Marcel.
 : Two authors: Proust, Marcel and Harold Pinter.
 : Three authors: Proust, Marcel, Harold Pinter and John Doe.
 : Four authors: Proust, Marcel, Harold Pinter, Jane Doe and John Doe.
 : Five or more: Proust, Marcel, Harold Pinter, Jane Doe, John Doe et al.
 :)
let $nrOfAuthors := count($biblModule/author)
let $shownAuthors := subsequence($biblModule/author, 1, 4)
let $moreAuthors := $nrOfAuthors gt 4
(: Editors in the editor role; they stand in for a missing author. :)
let $editorRoles := ('', 'ed', 'ed.', 'eds', 'eds.', 'editor', 'editors')
let $mainEditors := $biblModule/editor[normalize-space(.) ne ''][lower-case(normalize-space(@type)) = $editorRoles]
let $editorInAuthorSlot := normalize-space($biblModule/author[1]) eq "" and exists($mainEditors) and $biblModule/type/text() ne 'dictionary' and $biblModule/type/text() ne 'bible'
let $lastRenderedName := normalize-space(string-join(
        for $x in (
            if ($moreAuthors) then "et al."
            else if ($nrOfAuthors gt 1) then (if ($shownAuthors[last()]/lastname) then $shownAuthors[last()]/lastname else $shownAuthors[last()])
            else if (normalize-space(string-join($biblModule/author[1]/firstname, "")) ne "") then $biblModule/author[1]/firstname
            else $biblModule/author[1]/lastname
        ) return string($x), " "))
let $AuthorLine := 
    if (normalize-space($biblModule/author[1]) ne "") then
        <span class="library-{$view}author{if ($highlight eq "Author") then 'current' else ()}">
            {if ($biblModule/author[1]/lastname and $biblModule/author[1]/lastname ne "") then $biblModule/author[1]/lastname/node() else ()} 
            {if ($biblModule/author[1]/firstname and $biblModule/author[1]/firstname ne "") then <span>,  {$biblModule/author[1]/firstname/node()}</span> else ()}
            {for $a at $pos in $shownAuthors[position() gt 1]
             return <span>{if ($pos eq count($shownAuthors) - 1 and not($moreAuthors)) then " and " else ", "}{library-functions:furtherAuthorName($a)}</span>}
            {if ($moreAuthors) then " et al." else ()}
             {if (ends-with($lastRenderedName, ".")) then " " else ". "}
            </span>

(: No author: editors in the editor role take the author spot, capped at four. :)        
    else if ($editorInAuthorSlot) then
         <span class="library-{$view}author{if ($highlight eq "Author") then 'current' else ()}">{let $shown := subsequence($mainEditors, 1, 4)
            let $n := count($shown)
            let $more := count($mainEditors) gt 4
            return (
                for $e at $pos in $shown
                return (if ($pos eq 1) then () else if ($pos eq $n and not($more)) then " and " else ", ", $e/node()),
                if ($more) then " et al." else ()
            )
           } ({if (count($mainEditors) gt 1) then "eds." else if ($mainEditors[1]/@type) then $mainEditors[1]/data(@type) else "ed."}). </span>

(: Another scenario: it's a dictionary (<Type>dictionary</Type>): put "Dictionary. " in front of the title :)
    else if ($biblModule/type/text() eq "dictionary") then
        <span class="library-{$view}author{if ($highlight eq "Author") then 'current' else ()}">Dictionary. </span>
    else ()

(: Title 
 : *****
 : By inserting the "view" param into the span class, you get these two options:
 : - library-booktitle in the book view
 : - library-title in the browse view
 : If the $highlight param value is "Title", then "current" also gets added to it: library-titlecurrent
 :)
let $TitleLine := 
        <span class="library-{$view}title{if ($highlight eq "Title") then 'current' else ()}">
            {$biblModule/title/node()}
            {if ($biblModule/subtitle and $biblModule/subtitle ne "") then <span>: {$biblModule/subtitle}</span> else ()}
            {if ($biblModule/volume ne "") then <span>, Vol. {$biblModule/volume}</span> else ()}
        <br/></span>

(: Place & Publisher
 : *****************
 : The different scenarios are:
 : - one place, one publisher (London: Jonathan Cape)
 : - several places, one publisher (London / New York / Toronto: Oxford University Press)
 : - two pairs of place/publisher (London: J.M. Dent; New York: E.P. Dutton)
 :)
let $nrOfPlaces := count($biblModule/place)
let $PlaceAndPublisherLine :=
    if (count($biblModule/publisher) le 1) then
        <span>
          <span class="library-place{if ($highlight eq "Place") then 'current' else ()}">
            {for $p at $pos in $biblModule/place
             return
                if ($pos gt 1) then <span> / {$p/node()}</span> else $p/node()
               }
            {if (normalize-space($biblModule/place[1]) ne "") then ": " else ()}
          </span>
          <span class="library-publisher">{$biblModule/publisher/node()}{if ($biblModule/publisher ne "") then ", " else ()}            </span>
        </span>
    else  if (count($biblModule/publisher) gt 1 and count($biblModule/place) gt 1) then
        <span>
            {let $nrOfPublishers := count($biblModule/publisher)
             for $pl at $pos in $biblModule/publisher
             return
                (<span class="library-place{if ($highlight eq "Place") then 'current' else ()}">{$biblModule/place[$pos]}: </span>,<span class="library-publisher">{$pl}</span>, <span>{if ($pos lt $nrOfPublishers) then '; ' else ', '}</span>)
               
            }
        </span>
    else ()
    
(: Date
 : ****
 : special cases:
 : <date FE="yes">1884</date> = [1884]
 : <date>1986</date> <firstedition>1920</firstedition> = 1986 [1920]
 :)
let $DateLine := 
        <span class="library-date{if ($highlight eq "Date") then 'current' else ()}">
            {if ($biblModule/date[data(@FE)='yes']) then "[" else ()}{$biblModule/date/node()}{if ($biblModule/date[data(@FE)='yes']) then "]" else ()}{if ($biblModule/firstedition) then <span> [{$biblModule/firstedition/node()}]</span> else ()}
        </span>
        
(: Series :)
let $SeriesLine := if ($biblModule/series ne "") then ($biblModule/series,<br/>) else ()

(: Edition :)
let $editionText := normalize-space($biblModule/edition[1])
let $EditionLine := if ($editionText ne "") then
        (if (matches($editionText, '^\d+(st|nd|rd|th)$')) then $editionText || " edition" else $editionText, <br/>)
    else ()

(: Editor
 : ******
 : multiple editors possible, optionally with their role specified in a @type 
 :)
let $EditorLine := if ($biblModule/editor and $biblModule/editor[1] ne "") 
            then
                for $Editor in $biblModule/editor
                where not($editorInAuthorSlot and (some $m in $mainEditors satisfies $m is $Editor))
                return
                    (<span>{library-functions:editorRole($Editor/@type)}</span>,' ',$Editor/node(),<br/>)
            else ()

(: Location :)
let $LocationLine := if ($biblModule/location ne "") then (<span class="field-title">Location</span>,": ",$biblModule/location/node(),<br/>) else ()

(: Now return everything :)
return

    (
$AuthorLine, $TitleLine, $EditorLine, $PlaceAndPublisherLine, $DateLine, <br/>, $EditionLine, $SeriesLine, $LocationLine
    )


};

(: This function gets the information from the (optional) second module <module type="prop"></module> Proprietary History.
 : Again with the $highlight value to put inscriptions into bold if they are the active sorting thing in the browse view. 
 :)
declare function library-functions:propLabel($element as element()) as xs:string {
    if (name($element) eq 'dateofacquisition') then "Date of acquisition"
    else concat(upper-case(substring(name($element), 1, 1)), substring(name($element), 2))
};

declare function library-functions:propValue($element as element()) {
    if (name($element) eq 'dateofacquisition') then
        let $months := map {
            "01": "January", "02": "February", "03": "March", "04": "April",
            "05": "May", "06": "June", "07": "July", "08": "August",
            "09": "September", "10": "October", "11": "November", "12": "December"
        }
        let $date := tokenize($element, '-')
        return
            if (count($date) eq 3) then concat($date[3], ' ', $months($date[2]), ' ', $date[1])
            else if (count($date) eq 2) then concat('MM ', $months($date[2]), ' ', $date[1])
            else if (count($date) eq 1) then concat('YYYY ', $date[1])
            else 'Invalid date format'
    else library-functions:renderInline($element/node())
};

declare function library-functions:getProprietaryHistory($propModule as node(), $highlight as xs:string?) {
    for $element in $propModule/*[name() != 'type']
    where normalize-space($element) != ''
    return
        <span class="library-element {if ($highlight eq $element/name()) then 'current' else ()}">
            <span class="field-title">{library-functions:propLabel($element)}</span>: {library-functions:propValue($element)}<br/>
        </span>
};

(: This function gets the information from the (optional) third module <module type="reading"></module> Reading History.
 :)
declare function library-functions:getReadingHistory($readingModule as node(), $highlight as xs:string?) {
    <span class="readingHistory"><span class="readingHistoryHeader">Reading history</span>
        {library-functions:getReadingPeriods($readingModule, $highlight)}
    </span>
};

(: Reading periods with their source, without the box (used by the book page panel). :)
declare function library-functions:getReadingPeriods($readingModule as node(), $highlight as xs:string?) {
    let $months := map {
        "1": "January", "2": "February", "3": "March", "4": "April",
        "5": "May", "6": "June", "7": "July", "8": "August",
        "9": "September", "10": "October", "11": "November", "12": "December"
    }
    let $status := $readingModule/status
    let $readingDates := $readingModule/readingdate
    return
                for $readingDate in $readingDates
                let $from := $readingDate/from
                let $to := $readingDate/to
                let $source := $readingDate/source
                return
                    <span>
                        <span class="reading-period {if ($highlight eq 'readingdate') then 'highlight' else ()}">
                            {if ($from = $to) then
                                (: If <from> and <to> are identical, display only <from> :)
                                <span>
                                    {if ($from/@type = "exact") then
                                        fn:concat($from/day, " ", $months($from/month), " ", $from/year)
                                    else if ($from/@type = "season") then
                                        fn:concat($from/season, " ", $from/year)
                                    else if ($from/@type = "year") then
                                        $from/year
                                    else
                                        "Invalid date format"}
                                </span>
                            else
                                (: If <from> and <to> are different, display both :)
                                <span>
                                    {if ($from/@type = "exact") then
                                        fn:concat($from/day, " ", $months($from/month), " ", $from/year)
                                    else if ($from/@type = "season") then
                                        fn:concat($from/season, " ", $from/year)
                                    else if ($from/@type = "year") then
                                        $from/year
                                    else
                                        "Invalid date format"} —  
                                    {if ($to/@type = "exact") then
                                        fn:concat($to/day, " ", $months($to/month), " ", $to/year)
                                    else if ($to/@type = "season") then
                                        fn:concat($to/season, " ", $to/year)
                                    else if ($to/@type = "year") then
                                        $to/year
                                    else
                                        "Invalid date format"}
                                </span>
                            }
                        </span><br/>
                        <span><span class="field-title">Source</span>: <span class="{if ($highlight eq 'source') then 'highlight' else ()}">{$source}</span></span><br/><br/>
                    </span>
};

(: Copies inline markup through as-is; <ptr> becomes a link (bare <ptr>URL</ptr> is LEGACY). :)
declare function library-functions:renderInline($nodes as node()*) as node()* {
    for $node in $nodes
    return
        typeswitch ($node)
            case element(ptr) return
                let $url := if ($node/@target) then string($node/@target) else normalize-space($node)
                return
                    <a class="ptr" href="{$url}" target="_blank" rel="noopener">{
                        if (normalize-space($node) ne "" and $node/@target) then library-functions:renderInline($node/node())
                        else $url
                    }</a>
            case element() return
                element {node-name($node)} {$node/@*, library-functions:renderInline($node/node())}
            default return $node
};

(: Field content of module type="context", fixed order and labels. :)
declare function library-functions:getContextFields($contextModule as element()?) {
    let $order := ("primarymaterial", "secondaryscholarship", "note")
    let $labels := map {
        "primarymaterial": "Primary material",
        "secondaryscholarship": "Secondary scholarship",
        "note": "Notes"
    }
    for $name in $order
    let $items := $contextModule/*[local-name() eq $name][normalize-space(.) ne ""]
    where exists($items)
    return
        <div class="entry-panel-field">
            <div class="entry-panel-label">{$labels($name)}</div>
            {if (count($items) gt 1) then
                <ul class="entry-panel-list">{for $item in $items return <li>{library-functions:renderInline($item/node())}</li>}</ul>
             else <div>{library-functions:renderInline($items/node())}</div>}
        </div>
};

(: Content of module type="credit"; the chip or panel heading is the label. :)
declare function library-functions:getCreditFields($creditModule as element()?) {
    for $item in $creditModule/imagecredit[normalize-space(.) ne ""]
    return <div>{library-functions:renderInline($item/node())}</div>
};

(: Browse entry: chip row (provenance, reading traces, scholarly context, image credits) plus one hidden panel per chip.
 : Toggling is done by resources/scripts/entry-panels.js. :)
declare function library-functions:getEntryChips($book as element(), $highlight as xs:string?) {
    let $bookID := string($book/@id)
    let $idBase := "panel-" || replace($bookID, "[^A-Za-z0-9_-]", "_")
    let $prop := $book/module[@type eq "prop"][1]
    let $propFields := $prop/*[name() ne "type"][normalize-space(.) ne ""]
    let $acquired := tokenize(normalize-space($prop/dateofacquisition[1]), "-")[1]
    let $tracePages := $book/module/page[zone]
    let $withM := $tracePages[.//m]
    let $withoutM := $tracePages[not(.//m)]
    let $contextFields := library-functions:getContextFields($book/module[@type eq "context"][1])
    let $creditFields := library-functions:getCreditFields($book/module[@type eq "credit"][1])
    let $pp := function($n) { $n || (if ($n eq 1) then " p." else " pp.") }
    let $pageLinks := function($pages) {
        for $page at $pos in $pages
        let $nr := normalize-space($page/pagenumber[1])
        return (if ($pos gt 1) then ", " else (),
                <a href="../{$bookID}/index.html?page={replace($nr, ' ', '-_-')}">{library-functions:page-label($nr)}</a>)
    }
    let $chips := (
        if (exists($propFields)) then
            map { "id": $idBase || "-prov", "class": "chip-prov",
                  "label": "Provenance" || (if ($acquired ne "") then " · acquired " || $acquired else ""),
                  "body": for $e in $propFields return
                      <div class="entry-panel-field"><div class="entry-panel-label">{library-functions:propLabel($e)}</div><div>{library-functions:propValue($e)}</div></div> } else (),
        if (exists($tracePages)) then
            map { "id": $idBase || "-traces", "class": "chip-traces" || (if ($highlight eq "readingTraces") then " current" else ""),
                  "label": "Reading traces · " || $pp(count($tracePages)),
                  "body": (
                      if (exists($withM)) then
                          <div class="entry-panel-field"><div class="entry-panel-label">With marginalia · {$pp(count($withM))}</div><div>{$pageLinks($withM)}</div></div> else (),
                      if (exists($withoutM)) then
                          <div class="entry-panel-field"><div class="entry-panel-label">Other traces · {$pp(count($withoutM))}</div><div>{$pageLinks($withoutM)}</div></div> else ()) } else (),
        if (exists($contextFields)) then
            map { "id": $idBase || "-context", "class": "chip-context",
                  "label": "Scholarly context · " || count($contextFields),
                  "body": $contextFields } else (),
        if (exists($creditFields)) then
            map { "id": $idBase || "-credit", "class": "chip-credit",
                  "label": "Image credits",
                  "body": $creditFields } else ()
    )
    return
        if (empty($chips)) then ()
        else
            <div class="entry-chips-wrap">
                <div class="entry-chips">{
                    for $c in $chips
                    return <button type="button" class="entry-chip {$c?class}" aria-expanded="false" aria-controls="{$c?id}">{$c?label}</button>
                }</div>
                {for $c in $chips
                 return <div id="{$c?id}" class="entry-panel {$c?class}-panel" hidden="hidden">{$c?body}</div>}
            </div>
};


(: This function has to do with the Manuscript Links from the library to the BDMP genetic modules :)
declare function library-functions:ManuscriptLinkBookLevel($ManuscriptLinksBookLevel as node()) {
let $viewParam := request:get-parameter("view","")
return
    <span class="DU"><span class="ManuscriptLink"></span> 
    {if ($viewParam ne "book") then
         $ManuscriptLinksBookLevel
    else
      let $output := for $child in $ManuscriptLinksBookLevel/node() return if (name($child) eq "ref") then <a style="color:#999967;" href="../../{substring-before($child/@target,':')}/{substring-before(substring-after($child/@target,':'),',')}/{if ($child/@type eq "pagelink") then concat(substring-before(substring-after($child/@target,','),'['),"?view=imagetext#Ann_",substring-before(substring-after($child/@target,'['),']')) else if ($child/@type eq "sentencelink") then substring-after($child/@target,',') else ()}">{$child}</a> else $child
      return
         $output
     }
     </span>
};


(: This function has to do with the Manuscript Links from the library to the BDMP genetic modules :)
declare function library-functions:ManuscriptLinksZoneLevel($rtModule as node(), $bookID as xs:string?) {
<span class="DU"><span class="ManuscriptLink"></span> on page(s): 
 {let $nrOfMsLinks := count($rtModule/page/zone/rn/manuscriptLink)
  for $MsLink at $pos in $rtModule/page/zone/rn/manuscriptLink
  let $pageNr := $MsLink/ancestor::page/pagenumber/text()
  let $zoneNr := $MsLink/ancestor::zone/number/text()
  let $output := concat($pageNr,' [zone ',$zoneNr,']')
  let $outputWithLink := <a href="{$bookID}/index.html?page={$pageNr}&amp;zone={$zoneNr}" style="color:#999967;">{$output}</a>
  let $finalOutput := if ($bookID eq "nolink") then $output else if (request:get-parameter("view","") ne "book") then $output else $outputWithLink

  return
    ($finalOutput, if ($pos lt $nrOfMsLinks) then ', ' else '')
   }
</span>
};

(: This function retrieves the Library Name as specified in the <name> element in config.xml
 : and inserts it in the module header.
 :)
declare function library-functions:getLibraryName($node as node(), $model as map(*)) {
    let $libraryID := request:get-parameter("libraryID", ())
    let $configDoc := doc($config:data-root || '/' || $libraryID || '/config.xml')
    let $libraryName := $configDoc//title/text()
    return
        $libraryName
};

(: This function retrieves the Library subtitle as specified in the <subtitle> element in config.xml
 : and inserts it in the module header.
 :)
declare function library-functions:getSubtitle($node as node(), $model as map(*)) {
    let $libraryID := request:get-parameter("libraryID", "sample-library")
    let $configDoc := doc($config:data-root || '/' || $libraryID || '/config.xml')
    let $librarySubtitle := if ($configDoc//subtitle/text() ne '') then <span class="modulesubtitle">{$configDoc//subtitle/text()}</span> else ""
    return
        $librarySubtitle
};


(: This function is called in the search engine (search.xql) 
 : When there is a search hit from the reading traces module,
 : this function creates the html output of the search result.
 : search.xql passes a number of things into this function:
 : - $zone: the <zone> node that contains the search hit
 : - $bookID: the id of the current book
 : - the pagenumber, author, title and subtitle, used for the line at the top of the result.
 :)
declare function library-functions:readingTracesSearch($zone as node(), $bookID as xs:string, $pagenumber as xs:string, $author as xs:string, $title as xs:string, $subtitle as xs:string?) {

(: look in the config file for the server path to the images :)
let $libraryID := request:get-parameter("libraryID", "sample-library")
let $configDoc := doc($config:data-root || '/' || $libraryID || '/config.xml')
let $imgUrl := $configDoc//imgUrl/serverPath/text()
(: to process all of the tags that can occur inside of the "Extracts" element, 
 : as well as replace all occurrences of "/" by <br/>, I send the Extracts node to be processed
 : by the xslt stylesheet library-search-results-readingtraces.xsl :)
let $xsl := doc($config:app-root || "/resources/xslt/library-search-results-readingtraces.xsl")

return
    <div><a style="text-decoration:none;" href="../../{$libraryID}/{$bookID}/index.html?page={$pagenumber}&amp;zone={$zone/number/text()}">{if ($author ne " " and $author ne "") then concat($author, if (ends-with($author, ".")) then " " else ". ") else ()}<i>{$title}{if ($subtitle ne "") then <span>: {$subtitle}</span> else ()}</i>, {library-functions:page-ref($pagenumber)}<br/>
      <table class="libraryrt">
        <tr>
            <td valign="top"><img src="{if (starts-with($zone/facsimile/text(),'https')) then "" else $imgUrl}{$zone/facsimile/text()}"/></td>
            <td valign="top">
                <span class="rthead">Zone {$zone/number/text()}</span>
                <span class="rtcontent">
                    <b>Reading Trace:</b><br/> {util:expand($zone/rn/transcription)}<br/><br/>
                    <b>Marked Passage:</b><br/> {transform:transform($zone/rn/extracts,$xsl,<parameters></parameters>)}
                </span>
            </td>
        </tr>
      </table>
      </a>
    </div>
};


declare function library-functions:makeLibraryHomeLink($node as node(), $model as map(*)) {
let $view := request:get-parameter("view","")
return
    <a href="../home/welcome.html" style="text-decoration:none;color:#999967;">{templates:process($node/node(), $model)}</a>
};


(: Small difference in the nav between browse view and book view: the word "Manual" next to the icon in browse and search view :)
declare function library-functions:manualnav($node as node(), $model as map(*)) {
if (request:get-parameter("view","") ne "book") then <span class="manualnav">User Manual</span> else ()
};

(: This function fetches the html code for the home page of each library collection from "sample-library/home.xml" :)
declare function library-functions:createHomepage($node as node(), $model as map(*)) {
    let $libraryID := request:get-parameter("libraryID", ())
    let $homeDoc := doc($config:data-root || '/' || $libraryID || '/home.xml')
    return
            templates:process($homeDoc/*, $model)
};



