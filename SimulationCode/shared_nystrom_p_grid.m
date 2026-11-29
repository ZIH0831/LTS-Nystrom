function Plist = shared_nystrom_p_grid(trnwin)
%SHARED_NYSTROM_P_GRID Use the existing fractional training-window grid.
validateattributes(trnwin,{'numeric'},{'scalar','integer','>=',2});
Plist = unique(round([trnwin/6,trnwin/4,trnwin/3,trnwin/2]));
Plist = Plist(Plist>=1);
end
