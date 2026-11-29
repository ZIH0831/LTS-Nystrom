function static_check()
%STATIC_CHECK Check syntax and dependencies without locking parameter values.

root=fileparts(mfilename('fullpath'));
files=dir(fullfile(root,'**','*.m'));
parse_errors={};
for k=1:numel(files)
    path=fullfile(files(k).folder,files(k).name);
    messages=checkcode(path,'-id');
    for j=1:numel(messages)
        if startsWith(messages(j).id,'PARSE') || ...
                contains(lower(messages(j).message),'syntax')
            parse_errors{end+1}=sprintf('%s:%d %s',files(k).name, ... %#ok<AGROW>
                messages(j).line,messages(j).message);
        end
    end
end
if ~isempty(parse_errors)
    error('MATLAB parse errors:\n%s',strjoin(parse_errors,newline));
end

required={fullfile(root,'GYdata.mat'),fullfile(root,'CASEdatacode','scboot.m'), ...
    fullfile(root,'CASEdatacode','opt_block_length_REV_dec07.m')};
for k=1:numel(required)
    assert(isfile(required{k}),'Missing package dependency: %s',required{k});
end
fprintf('STATIC CHECK PASSED: %d MATLAB files; syntax and dependencies checked.\n',numel(files));
end
