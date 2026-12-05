# Please see the LICENSE.GPL file for copyright and distribution information

# Usage: gui.render(:to_ui,:script)
class RelaxNGUI_1_2 < CEWebS::View

  attr_reader :path, :id

  def initialize(file,schema,helper_files,strings,id,urls,path="/",language=["en"])
    #{{{
    @strings = strings
    @urls = urls
    @schema = schema
    @file_name = file
    @helper_files = helper_files
    @file = XML::Smart.open(file)
    @rpath = path
    if path.strip == "/" || path.strip == ""
      path = @schema.find("string(/r:element/@name)")
    end
    @language = language
    @sortables = -1
    @schema_path = path_to_schema_path(path)
    @schema_pos  = @schema.find(@schema_path)
    @path = path
    @id = id
    #}}}
  end

  def new_part(part)
    #{{{
    @schema_pos.each do |sp|
      # because columns are on level higher at choice or zeroOrMore level
      sp = sp.parent
      upath = []
      ui = sp.lfind("c:ui",@language)
      ui.find("c:list/c:column").each do |listitem|
        col = path_to_schema_path("#{@path}#{@id}/#{listitem.attributes['search'] ? listitem.attributes['search'] : listitem.text}")
        pdoc = XML::Smart.string(part)
        if listitem.attributes['ignoreunique'] != "true" && @schema.find(col + "/c:ui/c:unique").any?
          r = @schema.find(col).first
          unless r.nil?
            while r.path != sp.path
              if ['oneOrMore','optional','choice','zeroOrMore'].include?(kind(r))
                r = nil
                break
              end
              r = r.parent
            end
          end
          next if r.nil?
          upath << "#{listitem.text}=#{literal(pdoc.find("string(/*/" + listitem.text + ")"))}"
        end
      end
      @id = upath.length > 0 ? "[" + upath.join(" and ") + "]" : ""
      break
    end
    #}}}
  end

  def to_more(user,search,parameters)
    #{{{
    tpath = @path
    @path = File::dirname(@path)
    @schema_pos.each do |tp|
      sp = tp.parent
      ui = sp.lfind("c:ui",@language)
      heading = ui.sfind("c:heading")
      text    = ui.sffind("c:text")
      h1_(heading) unless heading == ""
      div_(:class => 'margin-bottom-huge') { text } unless text == ""
      crits = []
      XML::Smart.modify(search,"<search/>") do |doc|
        node = doc.find("/search/user[@id='#{user}']").first
        node = doc.root.add("user",:id => user) if node.nil?
        lnode = node.find("location[@path=\"#{path_to_send(tpath)}\"]").first
        lnode = node.add("location",:path => path_to_send(tpath)) if lnode.nil?
        if parameters.nil?
          crits = lnode.find("criteria").map { |c| [c.attributes["path"].to_s,c.attributes["value"].to_s] }
        else
          lnode.find("criteria").delete_all!
          parameters.each do |key,value|
            lnode.add("criteria",:path => key, :value => value)
          end
          crits = parameters
        end
      end
      columns = ui.find("c:list/c:column").map { |e| [e.attributes['search'] ? e.attributes['search'] : e.text,e.attributes['label']] }
      url = "&amp;CEWebS_id=&amp;CEWebS_path=#{path_to_send(tpath)}"
      i = 0
      form_(:class => 'margin-bottom-huge', :method => 'post', :action => @urls[:more_list] + url) do
        input_ :type => 'hidden', :name => 'CEWebS_search', :value => 'true'
        div_ :id => 'CEWebS_search' do
          crits.each do |key,value|
            div_ do
              button_ :class => 'margin-top-small', :type => 'button', :onclick => 'this.parentNode.remove(this)' do
                small_img_ 'list-remove', :alt => @strings.sfind('delsearch')
              end
              select_ :name => "CEWebS_spath_#{i}" do
                columns.each do |ckey,cvalue|
                  if key == ckey
                    option_ cvalue, :value => ckey, :selected => 'selected'
                  else
                    option_ cvalue, :value => ckey
                  end
                end
              end
              input_ :type => 'text', :name => "CEWebS_svalue_#{i}", :value => h_!(value)
            end
            i += 1
          end
        end
        div_(:class => 'margin-bottom-big margin-top-small') do
          button_ :onclick => 'addSearch()', :type => 'button' do
            small_img_ 'list-add', :alt => @strings.sfind('addsearch')
          end
        end
        input_ :type => 'submit', :value => @strings.sfind('search')
      end
      div_(:class => 'invisible', :id => 'CEWebS_addsearch') do
        div_ do
          button_ :type => 'button', :onclick => 'this.parentNode.remove(this)' do
            small_img_ 'list-remove', :alt => @strings.sfind('delsearch')
          end
          select_ :name => 'CEWebS_spath' do
            columns.each do |ckey,cvalue|
              option_ cvalue, :value => ckey
            end
          end
          input_ :type => 'text', :name => 'CEWebS_svalue', :value => ''
        end
      end
      javascript_ <<-end
        var i = #{i};
        function addSearch() {
          var text = document.getElementById('CEWebS_addsearch').innerHTML;
          text = text.replace(/CEWebS_spath/,"CEWebS_spath_" + i);
          text = text.replace(/CEWebS_svalue/,"CEWebS_svalue_" + i);
          document.getElementById('CEWebS_search').insertAdjacentHTML('beforeend',text);
          i += 1;
        }
      end
      pars = []
      columns.each do |key,value|
        par = crits.find_all{|k,v| k == key}.collect{|k,v| "contains(#{k},\"#{v.to_s.delete('"')}\")"}.join(' or ')
        pars << "(#{par})" unless par == ""
      end
      if kind(sp) == 'choice'
        npath ="[" + sp.find('r:element').map{|e| "name()='#{e.attributes['name']}'"}.join(" or ") + "]"
        print_list(sp,ui,'/*' + npath,false,pars.join(" and "))
      else
        print_list(sp,ui,'/' + sp.sfind('r:element/@name'),false,pars.join(" and "))
      end
    end
    nil
    #}}}
  end

  def to_ui(schema_pos=@schema_pos,level=0,path="")
    #{{{
    schema_pos.each do |sp|
      div_ :class => (level != 0 ? "border #{level == 1 ? '' : 'margin-left-huge '}margin-top-big" : nil) do
        case kind(sp)
          when "zeroOrMore", "oneOrMore"
            # can include one choice or one element (nothing else)
            ch = sp.find('r:*')
            if ch.length == 1 and kind(ch.first) == 'choice'
              fch = ch.first
              ui  = fch.lfind("c:ui",@language)
              print_header(level,ui)
              npath = "[" + fch.find('r:element').map{|e| "name()='#{e.attributes['name']}'"}.join(" or ") + "]"
              print_list(fch,ui,path + "/*" + npath)
            elsif ch.length == 1 and kind(ch.first) == 'element'
              ui = sp.lfind("c:ui",@language)
              print_header(level,ui)
              print_list(sp,ui,path + "/" + ch.first.attributes['name'])
            else
              div_ "RelaxNGui Rule: only 1 choice or 1 element inside #{kind(sp)}"
            end
          when "optional"
            # can include 1 element (nothing else)
            ch = sp.find('r:*')
            if ch.length == 1 and kind(ch.first) == 'element'
              fch = ch.first

              # if there is no element in the xml file
              ui = fch.lfind("c:ui",@language)
              if @file.find(@path + @id + path + "/" + fch.attributes["name"]).empty?
                print_optional(path + "/" + fch.attributes["name"],true) # show new icon
                print_header(level+1,ui)
              else
                print_optional(path + "/" + fch.attributes["name"],false) # show delete icon
                print_element(fch,level+1,ui,path) # print and possibly recurse
              end
            end
          when "choice"
            # TODO can include multiple elements (nothing else)
            div_ 'TODO: pure choice'
          else
            ui = sp.lfind("c:ui",@language)
            print_element(sp,level,ui,path)
        end
        nil
      end
    end
    nil
    #}}}
  end

  def set_value(operation,set,value)
    #{{{
    set = set.gsub(/\/\.\//,"/")

    @schema_pos.each do |sp|
      # if not in subtree
      return '' if @id == ''

      # because columns are on level higher at choice or zeroOrMore level
      sp = sp.parent

      upath = []
      ui = sp.lfind("c:ui",@language)
      ui.find("c:list/c:column").each do |listitem|
        col = path_to_schema_path("#{@path}#{@id}/#{listitem.attributes['search'] ? listitem.attributes['search'] : listitem.text}")
        if listitem.attributes['ignoreunique'] != "true" && @schema.find(col + "/c:ui/c:unique").any?
          if "/" + listitem.text == set
            upath << "#{listitem.text}=#{literal(value)}"
          else
            upath << "#{listitem.text}=#{literal(@file.find("string(" + @path + @id + "/" + listitem.text + ")"))}"
          end
        end
      end
      return upath.length > 0 ? "[" + upath.join(" and ") + "]" : ""
    end
    ""
    #}}}
  end

  def set_form(operation,set)
    #{{{
    schema_path = path_to_schema_path(@path+set)
    schema_pos  = @schema.find(schema_path)
    schema_pos.each do |sp|
      checkform = formatform = ""
      data = sp.find("r:data").first
      value = @file.sfind(@path + @id + set)
      out = capture_! { checkform, formatform = set_form_fields(sp,data,set,value) }
      if out != ''
        form_(:id => "CEWebS_#{path_to_id(set)}", :onsubmit => "#{checkform != "" ? "if (!#{checkform}){ return false; }; " : ""}setPath('#{set}',true,'#{operation}');#{formatform != "" ? "#{formatform};" : ""}return false;") do
          text_ out
          input_(:type => "submit", :value => @strings.sfind("set"))
        end
      end
      break
    end
    nil
    #}}}
  end

  # returns javascript for checking and for formatting the value
  def set_form_fields(sp,data,set,value)
    #{{{
      checkform = ""
      formatform = ""

      refchoice = Proc.new do |cchoice|
        select_(:name => 'CEWebS_value') do
          refpath = cchoice.first.attributes['refpath']
          helper = refpath[/^(\w+)::/,1]
          refpath = refpath.sub(/^(\w+)::/,"")
          opts = []
          if @helper_files.has_key?(helper)
            tmp = XML::Smart::open(@helper_files[helper])
            opts = tmp.find(refpath).to_a.map{|a| a.to_s}.uniq
          else
            opts = @file.find(@path + @id + set + "/" + refpath)
          end
          if opts.empty? # when no values found, use alt values
            cchoice.first.find("c:alt").each do |ele|
              option_ ele.to_s, (ele.to_s == value ? {:selected => 'selected'} : {})
            end
          else # when values found, use them
            opts.each do |ele|
              option_ ele.to_s, (ele.to_s == value ? {:selected => 'selected'} : {})
            end
          end
        end
      end

      unless data.nil?
        para = data.find("r:param")
        case data.attributes["type"]
          when "string"
            cchoice = data.find("c:choice")
            if cchoice.empty? # when no cewebs:choice
              if !data.find("c:link").empty? # when cewebs:link
                # the administration of the engine shows the links
                input_(:type => "text", :class => "size-xxl", :name => 'CEWebS_value', :value => h_!(value), :placeholder => 'CEWebS://')
              else
                if para.empty? # when no parameters
                  textarea_(value, :name => 'CEWebS_value', :class => 'size-max', :cols => '30', :rows => '3', :style => 'overflow:hidden', :onfocus => 'resize_textarea(this)', :onkeyup => 'resize_textarea(this)')
                else # when parameters
                  if !data.find("r:param[@name='pattern']").empty? # when pattern
                    checkform = "val_string_regex('#{path_to_id(set)}',new RegExp(/^#{data.find("string(r:param[@name='pattern'])")}$/),'#{@strings.sfind('nomatch')}')"
                  end
                  if data.find("r:param[@name='maxLength']").empty? # when no maxlenght
                    input_(:type => "text", :class => "size-xxl", :name => 'CEWebS_value', :value => h_!(value))
                  else # when maxlength
                    input_(:maxlength => "#{data.find("string(r:param[@name='maxLength'])")}", :type => "text", :class => "size-xxl", :name => 'CEWebS_value', :value => h_!(value))
                  end
                end
              end
            else # when cewebs:choice
              refchoice.call(cchoice)
            end
          when "integer", "short", "positiveInteger"
            cchoice = data.find("c:choice")
            if cchoice.empty? # when no cewebs:choice
              if para.empty? # when no parameters
                checkform = "val_integer('#{path_to_id(set)}',0,0,'#{@strings.sfind('noint')}')"
              else # when parameters
                min = data.find("string(r:param[@name='minInclusive'])")
                if min == ""
                  min = data.find("string(r:param[@name='minExclusive'])")
                  min = (min=="" ? 0 : min.to_i+1)
                else
                  min = (min=="" ? 0 : min.to_i)
                end
                max = data.find("string(r:param[@name='maxInclusive'])")
                if max == ""
                  max = data.find("string(r:param[@name='maxExclusive'])")
                  max = (max=="" ? 0 : max.to_i-1)
                else
                  max = (max=="" ? 0 : max.to_i)
                end
                min,max = max,min if min > max
                checkform = "val_integer('#{path_to_id(set)}',#{min},#{max},'#{@strings.sfind('noint')}')"
              end
              input_(:type => "text", :name => 'CEWebS_value', :value => value)
            else # when cewebs:choice
              refchoice.call(cchoice)
            end
          when "float"
            if para.empty? # when no parameters
              checkform = "val_float('#{path_to_id(set)}',0,0,'#{@strings.sfind('nofloat')}')"
            else # when parameters
              # FIXME
            end
            input_(:type => "text", :name => 'CEWebS_value', :value => value)
          when "boolean"
            select_(:name => 'CEWebS_value') do
              option_ "true",  ("true"  == value ? {:selected => "selected"} : {})
              option_ "false", ("false" == value ? {:selected => "selected"} : {})
            end
          when "date"
            date_('CEWebS_value', :value => value)
            formatform = "format_dateTime('#{path_to_id(set)}','#{@strings.sfind('dateformat')}')"
          when "time"
            dt = Time.parse(value) rescue Time.now
            time_('CEWebS_time', :hour => dt.strftime('%H'), :minute => dt.strftime('%M'))
            input_(:type => 'hidden', :value => '', :name => 'CEWebS_value')
            checkform = "collect_time('#{path_to_id(set)}')"
            formatform = "format_time('#{path_to_id(set)}','#{@strings.sfind('timeformat')}')"
          when "dateTime"
            dt = Time.xmlschema(value) rescue Time.now
            date_('CEWebS_date', :value => dt.strftime('%Y-%m-%d'))
            time_('CEWebS_time', :hour => dt.strftime('%H'), :minute => dt.strftime('%M'))
            input_(:type => 'hidden', :value => '', :name => 'CEWebS_value')
            checkform = "collect_dateTime('#{path_to_id(set)}')"
            formatform = "format_dateTime('#{path_to_id(set)}','#{@strings.sfind('datetimeformat')}')"
          else
            ""
        end
      end
      data = sp.find("r:choice/r:value")
      unless data.empty?
        select_(:name => 'CEWebS_value') do
          data.each do |ele|
            option_ ele.to_s, (ele.to_s == value ? {:selected => "selected"} : {})
          end
        end
      end
      [checkform,formatform]
    #}}}
  end

  def script
    #{{{
    javascript_ <<-end
      var editPost = "#{@urls[:edit_value]}".replace(/&amp;/gi,'&');
      var deletePost = "#{@urls[:delete_value]}".replace(/&amp;/gi,'&');
      var newPost = "#{@urls[:new_value]}".replace(/&amp;/gi,'&');
      var sortPost = "#{@urls[:sort_values]}".replace(/&amp;/gi,'&');
      var childUrls = [];
      childUrls['add_child'] = "#{@urls[:add_child]}".replace(/&amp;/gi,'&');
      childUrls['more_list'] = "#{@urls[:more_list]}".replace(/&amp;/gi,'&');
      childUrls['edit_child'] = "#{@urls[:edit_child]}".replace(/&amp;/gi,'&');
      childUrls['delete_child'] = "#{@urls[:delete_child]}".replace(/&amp;/gi,'&');
      var rPath = encodeURIComponent(Base64.encode("#{to_javascript(@rpath)}"));
      var xmlPath = encodeURIComponent(Base64.encode("#{to_javascript(@path)}"));
      var xmlId = encodeURIComponent(Base64.encode("#{to_javascript(@id)}"));
      var active = false;

      function byId(id) { return document.getElementById(id); }
      function toMarkup(text) {
        var div = document.createElement('div');
        div.textContent = text;
        return div.innerHTML.replace(/\\n/g,"<br/>");
      }
      function toggleElement(id) { byId(id).hidden = !byId(id).hidden; }

      // parameters are already encoded
      function sendParameters(url,parameters) {
        return fetch(url,{ method: 'post', body: new URLSearchParams(parameters) }).then(function(response) {
          return response.text().then(function(text) {
            if (!response.ok) throw new Error(text);
            return text;
          });
        }).catch(function(e) {
          active = false;
          alert(e.message);
          throw e;
        });
      }

      function setOrder(id) {
        byId(id + "_button").disabled = true;
        byId(id + "_button").blur();

        var order = Array.from(byId(id).querySelectorAll('tr.sort')).map(function(row) {
          return encodeURIComponent(Base64.encode(byId(row.id + '_data').textContent));
        });
        sendParameters(sortPost,'CEWebS_path=' + xmlPath + '&CEWebS_id=' + xmlId + '&CEWebS_set=' + encodeURIComponent(order.join(';')));
      }

      function setPath(set,save,operation) {
        if (active==true && !save)
          return false;
        active = true;
        var element_value = "";

        set = Base64.encode(set);
        var set_id = set.replace(/\\n|=/g,'');
        set = encodeURIComponent(set);
        if (save) {
          if (operation == "new" || operation == "edit") {
            var form = document.forms["CEWebS_" + set_id];
            element_value = "&" + new URLSearchParams(new FormData(form));
            byId(set_id).innerHTML = toMarkup(form.elements["CEWebS_value"].value);
            if (operation == "new") {
              byId("icon_" + set_id + "_new").className = 'invisible';
              byId("icon_" + set_id + "_edit").className = 'visible';
            }
          } else {
            byId(set_id).innerHTML = "";
            byId("icon_" + set_id + "_new").className = 'visible';
            byId("icon_" + set_id + "_edit").className = 'invisible';
          }
        }
        var op = "";
        if (operation == "edit")
          op = editPost;
        else if (operation == "new")
          op = newPost;
        else if (operation == "delete")
          op = deletePost;
        if (op != "") {
          sendParameters(op,'CEWebS_path=' + xmlPath + '&CEWebS_id=' + xmlId + '&CEWebS_set=' + set + element_value).then(function(text) {
            if (save) {
              if (operation != "delete")
                xmlId = encodeURIComponent(Base64.encode(text));
              active = false;
            } else {
              byId(set_id).innerHTML = text;
              document.forms["CEWebS_" + set_id].elements[0].focus();
            }
          });
        }
      }

      function change_location(base,path,upath) {
        tid = Base64.decode(decodeURIComponent(xmlId));
        tpath = Base64.decode(decodeURIComponent(xmlPath));
        url = "";
        if (base == "add_child" || base == "more_list")
          url = childUrls[base] + "&CEWebS_id=&CEWebS_path=" + encodeURIComponent(Base64.encode(tpath + tid + path)) + "&CEWebS_rpath=" + rPath + "&CEWebS_rid=" + xmlId;
        else if (base == "edit_child")
          url = childUrls[base] + "&CEWebS_id=" + encodeURIComponent(Base64.encode(upath)) + "&CEWebS_path=" + encodeURIComponent(Base64.encode(tpath + tid + path));
        else if (base == "delete_child")
          url = childUrls[base] + "&CEWebS_id=" + xmlId + "&CEWebS_path=" + xmlPath + "&CEWebS_del=" + encodeURIComponent(Base64.encode(tpath + tid + path + upath));
        else if (base == "add_optional_child")
          url = childUrls['add_child'] + "&CEWebS_optional=&CEWebS_id=" + xmlId + "&CEWebS_path=" + encodeURIComponent(Base64.encode(tpath + tid + path))
        if (base == "more_list" || base == "edit_child") {
          location.href = url;
        } else {
          // changes need a form
          var form = document.createElement('form');
          form.method = 'post';
          form.action = url;
          form.submit();
        }
      }

      function val_string_regex(id,regex,error) {
        if (!document.forms["CEWebS_" + id].elements["CEWebS_value"].value.match(regex)) {
          alert(error);
          return false;
        }
        return true;
      }
      function val_float(id,min,max,error) {
        var num = document.forms["CEWebS_" + id].elements["CEWebS_value"].value;
        if (num == "") return true;
        if (!num.match(/^(\\+|-)?\\d+\\.\\d+$/)) { alert(error); return false; }
        num = parseFloat(num);
        if (min != max && (num<min || num>max)) { alert(error); return false; }
        return true;
      }
      function val_integer(id,min,max,error) {
        var num = document.forms["CEWebS_" + id].elements["CEWebS_value"].value;
        if (num == "") return true;
        if (!num.match(/^(\\+|-)?\\d+$/)) { alert(error); return false; }
        num = parseInt(num);
        if (min != max && (num<min || num>max)) { alert(error); return false; }
        return true;
      }
      function collect_time(id) {
        var thour = document.forms["CEWebS_" + id].elements["CEWebS_time_hour"].value;
        var tminute = document.forms["CEWebS_" + id].elements["CEWebS_time_minute"].value;
        document.forms["CEWebS_" + id].elements["CEWebS_value"].value = thour + ":" + tminute + ":00";
        return true;
      }
      function collect_dateTime(id) {
        var tdate = document.forms["CEWebS_" + id].elements["CEWebS_date"].value;
        var thour = document.forms["CEWebS_" + id].elements["CEWebS_time_hour"].value;
        var tminute = document.forms["CEWebS_" + id].elements["CEWebS_time_minute"].value;
        document.forms["CEWebS_" + id].elements["CEWebS_value"].value = tdate + "T" + thour + ":" + tminute + ":00";
        return true;
      }
      function format_time(id,format) {
        var tdate = new Date();
        var rex = /(\\d\\d):(\\d\\d)/;
        var erg = rex.exec(byId(id).innerHTML);
        tdate.setHours(parseInt(erg[1]));
        tdate.setMinutes(parseInt(erg[2]));
        tdate.setSeconds(0);
        byId(id).innerHTML = tdate.strftime(format);
      }
      function format_dateTime(id,format) {
        var tdate = new Date();
        var rex = /(\\d\\d\\d\\d)-(\\d\\d)-(\\d\\d)(T(\\d\\d):(\\d\\d))?/;
        var erg = rex.exec(byId(id).innerHTML);
        tdate.setYear(parseInt(erg[1]));
        tdate.setMonth(parseInt(erg[2])-1);
        tdate.setDate(parseInt(erg[3]));
        if (erg[4]) {
          tdate.setHours(parseInt(erg[5]));
          tdate.setMinutes(parseInt(erg[6]));
          tdate.setSeconds(0);
        }
        byId(id).innerHTML = tdate.strftime(format);
      }

      function resize_textarea(txtBox) {
        txtBox.style.height = "auto";
        txtBox.style.height = Math.max(42,txtBox.scrollHeight) + "px";
      }
    end
    #}}}
  end

  def path_pos
    #{{{
    tp = File.dirname(@path)
    ppos = @schema_pos.first.parent
    path = @schema_path
    if kind(ppos) == 'choice' && ['zeroOrMore','oneOrMore'].include?(kind(ppos.parent))
      path = File.dirname(File.dirname(path))
    end
    if ['zeroOrMore','oneOrMore','optional'].include?(kind(ppos))
      path = File.dirname(path)
    end
    path = build_path_pos(path)
    res = []
    @schema.find(path).each do |e|
      res << tp + "/" + e.attributes['name']
    end
    (res << @path).join('|')
    #}}}
  end

  private
    def build_path_pos(path)
      #{{{
      t = +''
      # all elements before current node
      t << "#{path}/preceding-sibling::r:element"
      # or all elements under zeroOrMore, oneOrMore, optional
      t << "|#{path}/preceding-sibling::r:*[name()='zeroOrMore' or name()='oneOrMore' or name()='optional']/r:element"
      # or all elements in choices inside zeroOrMore, oneOrMore
      t << "|#{path}/preceding-sibling::r:*[name()='zeroOrMore' or name()='oneOrMore']/r:choice/r:element"
      #}}}
    end

    def print_header(level,ui)
      #{{{
      if level == 0
        unless ui.nil?
          heading = ui.sfind("c:heading")
          text    = ui.sffind("c:text")
          h1_(heading) unless heading == ""
          div_(:class => 'margin-bottom-huge') { text } unless text == ""
        end
      else
        unless ui.nil?
          heading = ui.sfind("c:heading")
          text = ui.sffind("c:text")
          unless heading == ""
            div_(:class => "big background-baseA margin-bottom-big") do
              strong_ heading
            end
          end
          div_(:class => 'margin-bottom-huge') { text } unless text == ""
        end
      end
      #}}}
    end

    def print_list(sp,ui,path,cutmax=true,filter="")
      #{{{
      choice = kind(sp) == 'choice'
      columns = {:path => [],:format => [],:unique => [], :unique_path => [], :datatype => [], :content => [], :cut => [], :sort => []}
      max = maxc = 0
      sortable = ui.find("boolean(c:list/@sortable)")
      cutmax = false if ui.find("boolean(c:list/@nonew)")

      table_ :class => 'nowrap' do
        thead_ do
          tr_ do
            if sortable
              td_ :class => 'invisible'
              td_ :class => 'margin-right-big'
            end
            td_ :class => 'margin-right-big'
            td_ :class => 'margin-right-big'
            max = ui.find("number(c:list/@max)")
            max = max.nan? ? 0 : max.to_i
            if choice
              th_ @strings.sfind('element'), :class => 'margin-left-big margin-right-big'
            end
            ui.find("c:list/c:column").each do |listitem|
              th_ listitem.attributes['hidden'] == 'true' ? '' : listitem.attributes['label'].to_s, :class => 'margin-left-big margin-right-big'
              col = listitem.attributes['search'] ? listitem.attributes['search'].to_s : listitem.text
              pcol = path_to_schema_path(@path + @id + path + '/' + col)
              scol = @schema.find(pcol).first
              unless scol.nil?
                columns[:content] << listitem.text
                columns[:cut] << listitem.attributes['cut']
                columns[:sort] << (listitem.attributes['sort'] == 'true' ? true : false)
                columns[:datatype] << scol.find("string(r:data/@type)")
                columns[:format] << case columns[:datatype].last
                  when "integer", "float" then " align-right"
                  else
                    ""
                end
                columns[:path] << col
                if listitem.attributes['ignoreunique'] != "true"  && scol.find("c:ui/c:unique").any?
                  columns[:unique_path] << col
                  columns[:unique] << @file.find(@path + @id + path + (filter == "" ? "" : "[#{filter}]") + "/" + columns[:path].last)
                end
              end
            end
          end
        end

        tbody_ :id => (sortable ? "sortable_#{@sortables += 1}" : nil) do
          if cutmax
            tr_ do
              if sortable
                td_ :class => 'invisible'
                td_ :class => 'margin-right-big' do
                  span_ :class => 'hidden' do
                    small_img_ 'weather-clear'
                  end
                end
              end
              if choice
                aid = path_to_id(path)
                td_ :class => 'margin-right-big' do
                  div_ do
                    print_working_new :onclick => "toggleElement('element_#{aid}')", :class => 'click'
                  end
                end
                td_ :class => 'margin-right-big' do
                  span_ :class => 'hidden' do
                    small_img_ 'weather-clear'
                  end
                end
                td_ :colspan => '5', :class => 'margin-left-big margin-right-big' do
                  a_ @strings.sfind("newentry"), :onclick => "toggleElement('element_#{aid}')", :class => 'click link'
                  div_ :id => "element_#{aid}", :hidden => 'hidden' do
                    sp.find("r:element").each do |e|
                      sui = e.lfind('c:ui',@language)
                      div_ do
                        a_ @strings.sfind("newentry") + ' "' + sui.sfind('c:row') + '"', :onclick => "change_location('add_child',\"#{path.sub(/\*\[([^\[]+\[[^\]]+\])*.*?\]$/,e.attributes['name'].to_s)}\",'')", :class => 'click link'
                      end
                    end
                  end
                end
              else
                td_ :class => 'margin-right-big' do
                  print_working_new :onclick => "change_location('add_child',\"#{exp_to_javascript(path)}\",'')", :class => 'click'
                end
                td_ :class => 'margin-right-big' do
                  span_ :class => 'hidden' do
                    small_img_ 'weather-clear'
                  end
                end
                td_ :colspan => '5', :class => 'margin-left-big margin-right-big' do
                  a_ @strings.sfind("newentry"), :onclick => "change_location('add_child',\"#{exp_to_javascript(path)}\",'')", :class => 'click link'
                end
              end
            end
          else
            max = 0
          end

          retfield = []
          0.upto((columns[:unique][0] || []).length-1) do |i|
            retdata = []

            upath = []
            columns[:unique_path].each_with_index do |up,j|
              upath << "#{up}=#{literal(columns[:unique][j][i])}"
            end
            upath = upath.length > 0 ? "[" + upath.join(" and ") + "]" : ""
            tnode = @file.find(@path + @id + path + upath).first
            next if tnode.nil?

            columns[:content].each_with_index do |colcontent,j|
              retdata << case columns[:datatype][j]
                when 'integer'; tnode.find("string(#{colcontent})").to_i
                when 'float'; tnode.find("string(#{colcontent})").to_f
                else
                  tnode.find("string(#{colcontent})")
              end
            end
            retfield << [tnode,upath,retdata]
          end

          unless sortable
            retfield = retfield.sort_by do |tn,up,rd|
              ret = []
              rd.each_with_index do |e,i|
                ret << e if columns[:sort][i]
              end
              ret
            end
            retfield.reverse! if max != 0
          end

          retfield.each_with_index do |rl,i|
            tnode, upath, retdata = rl
            if maxc == max and max != 0
              tr_ do
                td_(:colspan => '2', :class => 'margin-right-big') { space_ }
                td_ :colspan => '5', :class => 'margin-left-big margin-right-big' do
                  a_ @strings.sfind("more"), :onclick => "change_location('more_list',\"#{exp_to_javascript(path)}\",'')", :class => 'click link'
                end
              end
              break
            end
            tr_ :id => "sortable_#{@sortables}_#{i}", :class => 'sort' do
              # when a choice eleminate the generic [] and add the specific [] (the id)

              ### TODO replace with bracket eliminator from admin skeleton, plus replace everthing before | (pipe)
              tpath = choice ? path.sub(/\*\[([^\[]+\[[^\]]+\])*.*?\]$/,kind(tnode)) : path

              if sortable
                td_ tpath + upath, :id => "sortable_#{@sortables}_#{i}_data", :class => 'invisible'
                td_ :class => 'margin-right-big' do
                  small_img_ 'mail-send-receive', :class => 'handle', :alt => @strings.sfind('order')
                end
              end
              td_ :class => 'margin-right-big' do
                print_working_edit :onclick => "change_location('edit_child',\"#{exp_to_javascript(tpath)}\",\"#{exp_to_javascript(upath)}\")", :class => 'click'
              end
              td_ :class => 'margin-right-big' do
                print_working_delete :onclick => "if (confirm('#{@strings.sfind('suredelete')}')) { change_location('delete_child',\"#{exp_to_javascript(tpath)}\",\"#{exp_to_javascript(upath)}\") }", :class => 'click'
              end

              # add the row type for choices
              if choice
                spath = path_to_schema_path(tnode.path)
                sui = @schema.lfind("#{spath}/c:ui",@language)
                td_ :class => "margin-left-big margin-right-big" do
                  text_ h_!(sui.sfind("c:row"))
                end
              end
              retdata.each_with_index do |colcontent,j|
                td_ :class => "margin-left-big margin-right-big#{columns[:format][j]}" do
                  print_content(columns[:datatype][j],colcontent,columns[:cut][j])
                end
              end
            end
            maxc += 1
          end
        end
      end
      if sortable
        div_ :class => 'margin-top-huge' do
          button_ @strings.sfind('order_save'), :id => "sortable_#{@sortables}_button", :disabled => 'disabled', :onclick => "setOrder('sortable_#{@sortables}')"
        end
      end
      if sortable
        javascript_ <<-end
          jQuery("#sortable_#{@sortables}").sortable({
            axis: 'y',
            items: '.sort',
            handle: '.handle',
            update: function() { byId("sortable_#{@sortables}_button").disabled = false; }
          });
        end
      end
    #}}}
    end

    def print_optional(path,empty)
      #{{{
      table_ :class => 'margin-bottom-big' do
        tr_ do
          th_ :class => 'nowrap align-right margin-left-big margin-right-big background-baseB' do
            strong_ @strings.sfind("optional")
          end
          td_ :class => 'margin-left-big margin-right-big size-max background-baseB' do
            span_(:id => "icon_#{path_to_id(path)}_new", :class => (empty ? 'visible' : 'invisible')) do
              print_working_new :onclick => "change_location('add_optional_child',\"#{exp_to_javascript(path)}\",'')", :class => 'click'
            end
            span_(:id => "icon_#{path_to_id(path)}_edit", :class => (empty ? 'invisible' : 'visible')) do
              print_working_delete :onclick => "if (confirm('#{@strings.sfind('suredelete')}')) { change_location('delete_child',\"#{exp_to_javascript(path)}\",'') }", :class => 'click'
            end
          end
        end
      end
      #}}}
    end

    def print_element(sp,level,ui,path)
      #{{{
      path = (level == 0 ? '/.' : "#{path}/#{sp.attributes["name"]}")

      print_header(level,ui)
      attrs = sp.find("r:attribute")
      attro = sp.find("r:optional/r:attribute")
      if attrs.length > 0
        table_(:class => 'margin-bottom-big border') do
          attrs.each do |attr|
            print_attribute(attr,path,false)
          end
          attro.each do |attr|
            print_attribute(attr,path,true)
          end
        end
      end

      if sp.find("r:data").empty? && sp.find("r:choice/r:value").empty?
        ""
      else
        table_ do
          tr_ do
            td_ :class => 'nowrap align-right margin-left-big margin-right-big' do
              strong_ ui.sfind("c:label")
            end
            print_icons(ui,path,false)
            td_ :class => 'margin-left-big margin-right-big size-max', :id => path_to_id(path) do
              print_content sp.find("string(r:data/@type)"), @file.find("string(#{@path + @id + path})")
            end
          end
        end
      end

      sub = sp.find("r:element|r:optional[count(r:element)=1]|r:zeroOrMore|r:oneOrMore")
      to_ui(sub,level+1,level == 0 ? '' : path) unless sub.empty?
      #}}}
    end

    def print_attribute(sp,path,optional)
      #{{{
      path += "/@" + sp.attributes["name"]
      ui = sp.lfind("c:ui",@language)
      return unless ui.find("c:hidden").empty?
      tr_ do
        th_ :class => 'nowrap align-right margin-left-big margin-right-big' do
          strong_ ui.sfind("c:label")
        end
        print_icons(ui,path,optional)
        td_ :class => 'margin-left-big margin-right-big size-max', :id => path_to_id(path) do
          print_content sp.find("string(r:data/@type)"), @file.find("string(#{@path + @id + path})")
        end
      end
      #}}}
    end

    def print_icons(ui,path,optional)
      #{{{
      td_ :class => 'nowrap' do
        if ui.find("c:readonly").empty?
          if optional
            empty = @file.find(@path + @id + path).empty?
            span_(:id => "icon_#{path_to_id(path)}_new", :class => (empty ? 'visible' : 'invisible')) do
              print_working_new :onclick => "setPath('#{path}',false,'new');", :class => 'click'
            end
            span_(:id => "icon_#{path_to_id(path)}_edit", :class => (empty ? 'invisible' : 'visible')) do
              print_working_edit :onclick => "setPath('#{path}',false,'edit');", :class => 'click margin-right-small'
              print_working_delete :onclick => "if (confirm('#{@strings.sfind('suredelete')}')) { setPath('#{path}',true,'delete'); }", :class => 'click'
            end
          else
            print_working_edit :onclick => "setPath('#{path}',false,'edit');", :class => 'click'
          end
        else
          print_readonly
        end
      end
      #}}}
    end

    def print_content(type,cont,cut=nil)
      #{{{
      cont = cont.to_s
      short = cut.nil? || cont.length < cut.to_i ? h_!(cont).gsub(/\n/,"<br/>") : h_!(cont[0,cut.to_i]) + (cut.to_i == 0 ? "" : "...")
      format = { 'dateTime' => 'datetimeformat', 'time' => 'timeformat', 'date' => 'dateformat' }[type]
      if format && cont != ''
        text_ Time.parse(cont).strftime(@strings.sfind(format))
      elsif type == 'anyURI'
        a_(:href => h_!(cont)) { short }
      else
        text_ short
      end
      #}}}
    end

    def print_readonly
      #{{{
      small_img_ "emblem-readonly", :alt => @strings.sfind('readonly')
      #}}}
    end
    def print_working_new   (a) print_working_general(a,"document-new",     @strings.sfind('new')   ) end
    def print_working_edit  (a) print_working_general(a,"edit-find-replace",@strings.sfind('edit')  ) end
    def print_working_delete(a) print_working_general(a,"edit-delete",      @strings.sfind('delete')) end
    def print_working_general(a,img,string)
      #{{{
      a_ a do
        small_img_ img, :alt => string
      end
      #}}}
    end

    def path_to_schema_path(path)
      #{{{

      # all names
      # if names present, it must be a choice -> always connect names with or
      r = /name\(\)\s*=\s*(['][^']+[']|["][^"]+["])?/
      # cut out all irrelevant (nested) []
      tpath = path.gsub(CEWebS::Configuration::PREDICATE) do |m|
        t = m.scan(r).flatten.map{|e| "@name=#{e}"}.join(' or ')
        t == '' ? t : "[#{t}]"
      end
      tpath = tpath.split("\/").collect do |i|
        case i
          when "."
            nil
          when ""
            ""
          when /^@/
            "r:attribute[@name='#{i[1..-1]}']"
          when /^\*$/
            "r:element"
          when /^\*(\[[^\]]+\])$/
            "r:element#{$1}"
          else
            "r:element[@name='#{i}']"
        end
      end.compact.join('//')

      if tpath == ""
        "."
      else
        npath = []
        @schema.find(tpath).each do |n|
          tp = ""
          while n.is_a?(XML::Smart::Dom::Element)
            tp = '/' + (%w{element attribute}.include?(kind(n)) ? "r:#{kind(n)}[@name='#{n.attributes['name']}']" : "r:#{kind(n)}") + tp
            n = n.parent
          end
          npath << tp
        end
        npath = npath.min{|a,b| a.length <=> b.length}
        npath.nil? ? "." : npath
      end
      #}}}
    end

    def literal(value) CEWebS::Configuration::literal(value.to_s) end

    # element name, nil for the document
    def kind(node)
      node.is_a?(XML::Smart::Dom::Element) ? node.qname.name : nil
    end

    def path_to_id(path)
      [path].pack('m').gsub(/\n|=/,'')
    end
    def path_to_send(path)
      RelaxNGUI::path_to_send(path)
    end
    # for script elements
    def to_javascript(exp)
      exp.gsub(/["\\]/) { |m| "\\#{m}" }.gsub('</','<\/')
    end
    # for onclick="..."
    def exp_to_javascript(exp)
      to_javascript(exp).gsub('&','&amp;').gsub('<','&lt;')
    end
end

class RelaxNGUI
  def self::new(file,schema,helper_files,strings,id,urls,path="/",language=["en"])
    ts = XML::Smart.open(schema)
    ts.register_namespace 'r', 'http://relaxng.org/ns/structure/1.0'
    ts.register_namespace 'c', 'http://www.cewebs.org'
    case ts.find('string(/r:element/@c:uiversion)')
      when '1.2'
        RelaxNGUI_1_2.new(file,ts,helper_files,strings,id,urls,path,language)
      else
        raise CEWebS::Error.new('RelaxNGUI version not suitable (uiversion not present, or wrong)!',500)
    end
  end

  def self::path_to_send(path)
    [path].pack('m0').gsub(/=/,'%3D').gsub(/\+/,'%2B')
  end
end
