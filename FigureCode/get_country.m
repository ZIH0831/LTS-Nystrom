function country = get_country(index)
    % 创建一个映射，根据输入的股指名称返回对应的国家
    switch index
        case 'GY'
            country = 'us';  % 假设 GY 是美国股指
        case 'FTSE100'
            country = 'uk';  % FTSE100 是英国股指
        case 'FTSEALL'
            country = 'uk';  % FTSEALL 是英国股指
        case 'CAC40'
            country = 'fra'; % CAC40 是法国股指
        case 'SBF250'
            country = 'fra'; % SBF250 是法国股指
        case 'NKY225'
            country = 'jpn'; % NKY225 是日本股指
        case 'TOPIX'
            country = 'jpn'; % TOPIX 是日本股指
        case 'TSX300'
            country = 'can'; % TSX300 是加拿大股指
        case 'CADX'
            country = 'can'; % CADX 是加拿大股指
        case 'SBF120'
            country = 'fra'; % SBF120 是法国股指
        otherwise
            country = 'unknown'; % 未知股指
    end
end